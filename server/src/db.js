import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

import { isExpired, looksLikeGs1, parseGs1, todayIsoDate } from './gs1.js';
import {
  DEMO_EMPLOYEES,
  DEMO_PACKING_BINS,
  DEMO_PRODUCTS,
  GROUP_CATEGORIES,
} from './seed_data.js';

export const RESUME_COOLDOWN_SECONDS = 60;
export const BIN_COOLDOWN_MINUTES = 120;
export const LOW_STOCK_THRESHOLD = 10;

function sanitizePipe(raw) {
  return String(raw ?? '')
    .replaceAll('|', '/')
    .replaceAll('\r', ' ')
    .replaceAll('\n', ' ')
    .trim();
}

function compareLocationBarcode(a, b) {
  const segA = String(a || '').split('.').map((n) => Number.parseInt(n, 10) || 0);
  const segB = String(b || '').split('.').map((n) => Number.parseInt(n, 10) || 0);
  const len = Math.max(segA.length, segB.length);
  for (let i = 0; i < len; i++) {
    const diff = (segA[i] ?? 0) - (segB[i] ?? 0);
    if (diff !== 0) return diff;
  }
  return String(a).localeCompare(String(b));
}

function orderPriorityRank(groupName, category) {
  if (category === 'standard' || category === 'd2p') return 0;
  if (groupName === 'Group5') return 1;
  if (groupName === 'Group4') return 2;
  return 3;
}

export class PharmaPickDatabase {
  constructor(dbPath) {
    if (dbPath !== ':memory:') {
      fs.mkdirSync(path.dirname(dbPath), { recursive: true });
    }
    this.db = new DatabaseSync(dbPath);
    this.db.exec('PRAGMA journal_mode = WAL;');
    this.db.exec('PRAGMA foreign_keys = ON;');
    this.#initSchema();
  }

  #initSchema() {
    this.db.exec(`
      CREATE TABLE IF NOT EXISTS employees (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT UNIQUE NOT NULL,
        name TEXT NOT NULL,
        role TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS locations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT UNIQUE NOT NULL,
        zone TEXT NOT NULL,
        aisle TEXT NOT NULL,
        shelf_no INTEGER NOT NULL,
        col_no INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS products (
        id INTEGER PRIMARY KEY,
        sku TEXT UNIQUE NOT NULL,
        gtin TEXT NOT NULL,
        name TEXT NOT NULL,
        unit TEXT NOT NULL,
        batch_lot TEXT NOT NULL,
        expiry_date TEXT NOT NULL,
        requires_cold_chain INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS inventory (
        product_id INTEGER PRIMARY KEY REFERENCES products(id),
        location_id INTEGER NOT NULL REFERENCES locations(id),
        qty INTEGER NOT NULL DEFAULT 50
      );

      CREATE TABLE IF NOT EXISTS pick_bins (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        qr_code TEXT UNIQUE NOT NULL,
        label TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_number TEXT NOT NULL,
        group_name TEXT NOT NULL,
        category TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'open',
        pick_bin TEXT,
        picking_active INTEGER NOT NULL DEFAULT 0,
        active_picker TEXT,
        stopped_at INTEGER,
        created_at INTEGER NOT NULL,
        completed_at INTEGER
      );

      CREATE TABLE IF NOT EXISTS order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL REFERENCES products(id),
        qty INTEGER NOT NULL,
        picked_qty INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS pick_tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_item_id INTEGER NOT NULL REFERENCES order_items(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL REFERENCES products(id),
        location_id INTEGER NOT NULL REFERENCES locations(id),
        qty INTEGER NOT NULL,
        picked_qty INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending',
        picker TEXT,
        picked_at INTEGER
      );

      CREATE TABLE IF NOT EXISTS order_bins (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
        qr_code TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        UNIQUE(order_id, qr_code)
      );

      CREATE TABLE IF NOT EXISTS picked_units (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
        task_id INTEGER NOT NULL REFERENCES pick_tasks(id) ON DELETE CASCADE,
        gtin TEXT NOT NULL,
        batch TEXT NOT NULL,
        expiry_date TEXT NOT NULL,
        serial TEXT NOT NULL,
        picked_at INTEGER NOT NULL,
        UNIQUE(order_id, serial)
      );

      CREATE TABLE IF NOT EXISTS scan_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        boot_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        type TEXT NOT NULL,
        order_number TEXT NOT NULL DEFAULT '',
        task_id INTEGER NOT NULL DEFAULT 0,
        bin TEXT NOT NULL DEFAULT '-',
        item TEXT NOT NULL DEFAULT '',
        barcode TEXT NOT NULL DEFAULT '',
        detail TEXT NOT NULL DEFAULT '',
        picker TEXT NOT NULL DEFAULT '',
        epoch_sec INTEGER NOT NULL,
        uptime_ms INTEGER NOT NULL DEFAULT 0,
        offline INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        UNIQUE(boot_id, seq)
      );

      CREATE TABLE IF NOT EXISTS device_meta (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        wave_version INTEGER NOT NULL DEFAULT 1,
        last_seen_ms INTEGER NOT NULL DEFAULT 0,
        uptime_ms INTEGER NOT NULL DEFAULT 0,
        ap_ip TEXT NOT NULL DEFAULT '192.168.4.1',
        sta_ip TEXT NOT NULL DEFAULT '',
        active_picker TEXT NOT NULL DEFAULT '',
        active_mode TEXT NOT NULL DEFAULT '',
        active_order_id INTEGER NOT NULL DEFAULT 0,
        active_order_number TEXT NOT NULL DEFAULT '',
        last_scanned TEXT NOT NULL DEFAULT '',
        last_burst_count INTEGER NOT NULL DEFAULT 0,
        last_burst_id INTEGER NOT NULL DEFAULT 0
      );
    `);

    const meta = this.db.prepare('SELECT id FROM device_meta WHERE id = 1').get();
    if (!meta) {
      this.db.prepare('INSERT INTO device_meta (id) VALUES (1)').run();
      this.#seedInitialData();
    }
  }

  #seedInitialData() {
    const now = Date.now();
    const insEmp = this.db.prepare('INSERT OR IGNORE INTO employees (code, name, role) VALUES (?, ?, ?)');
    for (const e of DEMO_EMPLOYEES) {
      insEmp.run(e.code, e.name, e.role);
    }

    const insLoc = this.db.prepare(
      'INSERT OR IGNORE INTO locations (barcode, zone, aisle, shelf_no, col_no) VALUES (?, ?, ?, ?, ?)'
    );
    const getLoc = this.db.prepare('SELECT id FROM locations WHERE barcode = ?');
    const insProd = this.db.prepare(
      'INSERT OR IGNORE INTO products (id, sku, gtin, name, unit, batch_lot, expiry_date, requires_cold_chain) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    );
    const insInv = this.db.prepare(
      'INSERT OR IGNORE INTO inventory (product_id, location_id, qty) VALUES (?, ?, ?)'
    );

    for (const p of DEMO_PRODUCTS) {
      const [z, a, s, c] = p.loc.split('.');
      insLoc.run(p.loc, z === '2' ? 'Cold-2' : 'Amb-1', `${z}.${a}`, Number(s), Number(c));
      const locRow = getLoc.get(p.loc);
      insProd.run(p.id, p.sku, p.gtin, p.name, p.unit, p.batchLot, p.expiryDate, p.cold ? 1 : 0);
      insInv.run(p.id, locRow.id, p.stock);
    }

    const insBin = this.db.prepare('INSERT OR IGNORE INTO pick_bins (qr_code, label) VALUES (?, ?)');
    for (const b of DEMO_PACKING_BINS) {
      insBin.run(b.qrCode, b.label);
    }

    // Seed 1 completed order with serialized GS1 packs + realistic hourly pick events
    // so Completed Picks recall audit & Productivity Graph look meaningful immediately.
    const completedAt = now - 35 * 60 * 1000;
    const createdAt = now - 95 * 60 * 1000;
    const ord0 = this.db
      .prepare(
        `INSERT INTO orders (order_number, group_name, category, status, pick_bin, picking_active, active_picker, created_at, completed_at)
         VALUES ('RX-1000', 'Group1', 'standard', 'completed', 'PCK-BIN-020', 0, 'M. Chen', ?, ?)`
      )
      .run(createdAt, completedAt);
    const ord0Id = Number(ord0.lastInsertRowid);
    this.db
      .prepare('INSERT INTO order_bins (order_id, qr_code, created_at) VALUES (?, ?, ?)')
      .run(ord0Id, 'PCK-BIN-020', createdAt + 120000);

    const p1 = DEMO_PRODUCTS[0];
    const p2 = DEMO_PRODUCTS[1];
    const loc1 = getLoc.get(p1.loc).id;
    const loc2 = getLoc.get(p2.loc).id;

    const oi1 = Number(
      this.db
        .prepare('INSERT INTO order_items (order_id, product_id, qty, picked_qty) VALUES (?, ?, 2, 2)')
        .run(ord0Id, p1.id).lastInsertRowid
    );
    const pt1 = Number(
      this.db
        .prepare(
          `INSERT INTO pick_tasks (order_item_id, product_id, location_id, qty, picked_qty, status, picker, picked_at)
           VALUES (?, ?, ?, 2, 2, 'picked', 'M. Chen', ?)`
        )
        .run(oi1, p1.id, loc1, completedAt - 180000).lastInsertRowid
    );
    const oi2 = Number(
      this.db
        .prepare('INSERT INTO order_items (order_id, product_id, qty, picked_qty) VALUES (?, ?, 1, 1)')
        .run(ord0Id, p2.id).lastInsertRowid
    );
    const pt2 = Number(
      this.db
        .prepare(
          `INSERT INTO pick_tasks (order_item_id, product_id, location_id, qty, picked_qty, status, picker, picked_at)
           VALUES (?, ?, ?, 1, 1, 'picked', 'M. Chen', ?)`
        )
        .run(oi2, p2.id, loc2, completedAt).lastInsertRowid
    );

    const insPack = this.db.prepare(
      'INSERT INTO picked_units (order_id, task_id, gtin, batch, expiry_date, serial, picked_at) VALUES (?, ?, ?, ?, ?, ?, ?)'
    );
    insPack.run(ord0Id, pt1, p1.gtin, p1.batchLot, p1.expiryDate, 'SN-DEMO-1001A', completedAt - 240000);
    insPack.run(ord0Id, pt1, p1.gtin, p1.batchLot, p1.expiryDate, 'SN-DEMO-1001B', completedAt - 180000);
    insPack.run(ord0Id, pt2, p2.gtin, p2.batchLot, p2.expiryDate, 'SN-DEMO-1002A', completedAt);

    // Seed hourly shift picks across recent hours for the Products Picked Per Hour chart
    const insEv = this.db.prepare(`
      INSERT OR IGNORE INTO scan_events
        (boot_id, seq, type, order_number, task_id, bin, item, barcode, detail, picker, epoch_sec, uptime_ms, offline, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    `);
    const hourlyPattern = [
      { hoursAgo: 5, count: 6, picker: 'A. Jansen' },
      { hoursAgo: 4, count: 11, picker: 'M. Chen' },
      { hoursAgo: 3, count: 14, picker: 'M. Chen' },
      { hoursAgo: 2, count: 9, picker: 'S. Bakker' },
      { hoursAgo: 1, count: 16, picker: 'M. Chen' },
      { hoursAgo: 0, count: 4, picker: 'M. Chen' },
    ];
    let seedSeq = 1;
    for (const slot of hourlyPattern) {
      for (let i = 0; i < slot.count; i++) {
        const tsMs = now - slot.hoursAgo * 3600 * 1000 - (slot.count - i) * 90 * 1000;
        const prod = DEMO_PRODUCTS[(seedSeq - 1) % 8];
        insEv.run(
          'seed-shift',
          seedSeq++,
          'PICKED',
          'RX-1000',
          pt1,
          prod.loc,
          prod.name,
          prod.sku,
          'Shift pick confirmed',
          slot.picker,
          Math.floor(tsMs / 1000),
          seedSeq * 1000,
          0,
          tsMs
        );
      }
    }

    // Seed 4 open orders across Ambient & Cool queues
    this.placeOrder({
      items: [
        { productId: 1, qty: 2 },
        { productId: 3, qty: 1 },
        { productId: 5, qty: 1 },
      ],
      groupName: 'Group1',
      category: 'standard',
    });
    this.placeOrder({
      items: [
        { productId: 2, qty: 2 },
        { productId: 9, qty: 1 },
      ],
      groupName: 'Group3',
      category: 'd2p',
    });
    this.placeOrder({
      items: [
        { productId: 15, qty: 2 },
        { productId: 17, qty: 1 },
      ],
      groupName: 'Group2',
      category: 'standard',
    });
    this.placeOrder({
      items: [
        { productId: 7, qty: 1 },
        { productId: 14, qty: 1 }, // Includes expired demo medicine for testing rejection!
      ],
      groupName: 'Group5',
      category: 'red',
    });
  }

  getEmployees() {
    return this.db.prepare('SELECT id, code, name, role FROM employees ORDER BY code ASC').all();
  }

  getProducts() {
    const rows = this.db
      .prepare(`
        SELECT p.id, p.sku, p.gtin, p.name, p.unit, p.batch_lot, p.expiry_date,
               p.requires_cold_chain, i.qty AS stock, l.barcode AS location_barcode
        FROM products p
        JOIN inventory i ON i.product_id = p.id
        JOIN locations l ON l.id = i.location_id
        ORDER BY p.requires_cold_chain ASC, p.id ASC
      `)
      .all();

    return rows.map((r) => ({
      id: r.id,
      sku: r.sku,
      gtin: r.gtin,
      name: r.name,
      unit: r.unit,
      batchLot: r.batch_lot,
      expiryDate: r.expiry_date,
      requiresColdChain: Boolean(r.requires_cold_chain),
      stock: r.stock,
      locationBarcode: r.location_barcode,
      isExpired: isExpired(r.expiry_date),
      isLowStock: r.stock < LOW_STOCK_THRESHOLD,
    }));
  }

  getLocations() {
    return this.db
      .prepare('SELECT id, barcode, zone, aisle, shelf_no, col_no FROM locations ORDER BY id ASC')
      .all();
  }

  getPackingBinsStatus(nowMs = Date.now()) {
    const bins = this.db.prepare('SELECT id, qr_code, label FROM pick_bins ORDER BY id ASC').all();
    const activeRows = this.db
      .prepare(`
        SELECT ob.qr_code, o.order_number, o.active_picker
        FROM order_bins ob
        JOIN orders o ON o.id = ob.order_id
        WHERE o.status IN ('open', 'picking')
      `)
      .all();
    const activeByBin = new Map(activeRows.map((r) => [r.qr_code.toUpperCase(), r]));

    const completedRows = this.db
      .prepare(`
        SELECT ob.qr_code, MAX(o.completed_at) AS last_completed_at
        FROM order_bins ob
        JOIN orders o ON o.id = ob.order_id
        WHERE o.status = 'completed' AND o.completed_at IS NOT NULL
        GROUP BY ob.qr_code
      `)
      .all();
    const completedByBin = new Map(completedRows.map((r) => [r.qr_code.toUpperCase(), r.last_completed_at]));

    const cooldownMs = BIN_COOLDOWN_MINUTES * 60 * 1000;
    return bins.map((b) => {
      const key = b.qr_code.toUpperCase();
      const active = activeByBin.get(key);
      if (active) {
        return {
          id: b.id,
          qrCode: b.qr_code,
          label: b.label,
          status: 'in_use',
          orderNumber: active.order_number,
          activePicker: active.active_picker || '',
          cooldownMinsRemaining: 0,
        };
      }
      const lastDone = completedByBin.get(key);
      if (lastDone && nowMs - lastDone < cooldownMs) {
        const mins = Math.ceil((cooldownMs - (nowMs - lastDone)) / 60000);
        return {
          id: b.id,
          qrCode: b.qr_code,
          label: b.label,
          status: 'cooldown',
          orderNumber: null,
          activePicker: '',
          cooldownMinsRemaining: mins,
        };
      }
      return {
        id: b.id,
        qrCode: b.qr_code,
        label: b.label,
        status: 'available',
        orderNumber: null,
        activePicker: '',
        cooldownMinsRemaining: 0,
      };
    });
  }

  releaseBin(qrCode) {
    const code = String(qrCode ?? '').trim().toUpperCase();
    const active = this.db
      .prepare(`
        SELECT 1 FROM order_bins ob
        JOIN orders o ON o.id = ob.order_id
        WHERE UPPER(ob.qr_code) = ? AND o.status IN ('open', 'picking')
        LIMIT 1
      `)
      .get(code);
    if (active) {
      return { ok: false, error: `Bin ${code} is currently held by an active order.` };
    }
    this.db.prepare('DELETE FROM order_bins WHERE UPPER(qr_code) = ?').run(code);
    return { ok: true, qrCode: code };
  }

  restockProduct(productId, delta = 25) {
    const amount = Number.parseInt(String(delta), 10);
    if (!Number.isFinite(amount) || amount === 0) {
      return { ok: false, error: 'Invalid restock quantity.' };
    }
    const row = this.db.prepare('SELECT qty FROM inventory WHERE product_id = ?').get(productId);
    if (!row) return { ok: false, error: 'Product not found.' };
    const nextQty = Math.max(0, row.qty + amount);
    this.db.prepare('UPDATE inventory SET qty = ? WHERE product_id = ?').run(nextQty, productId);
    return { ok: true, productId, qty: nextQty };
  }

  /**
   * Client-side Order Portal placement with strict Group -> Category rules
   * and automatic Ambient (-A) / Cold-Chain (-B) order splitting.
   */
  placeOrder({ items, groupName = 'Group1', category = 'standard' }) {
    const validItems = (Array.isArray(items) ? items : [])
      .map((i) => ({ productId: Number(i.productId), qty: Number.parseInt(String(i.qty), 10) }))
      .filter((i) => Number.isInteger(i.productId) && Number.isInteger(i.qty) && i.qty >= 1);

    if (validItems.length === 0) {
      return { ok: false, error: 'Cart is empty.' };
    }

    const allowedCats = GROUP_CATEGORIES[groupName];
    const safeGroup = allowedCats ? groupName : 'Group1';
    const safeCategory =
      allowedCats && allowedCats.includes(category) ? category : GROUP_CATEGORIES[safeGroup][0];

    const getProd = this.db.prepare(`
      SELECT p.id, p.requires_cold_chain, i.location_id
      FROM products p
      JOIN inventory i ON i.product_id = p.id
      WHERE p.id = ?
    `);

    const resolved = [];
    for (const item of validItems) {
      const prod = getProd.get(item.productId);
      if (prod) {
        resolved.push({
          productId: prod.id,
          qty: item.qty,
          cold: Boolean(prod.requires_cold_chain),
          locationId: prod.location_id,
        });
      }
    }
    if (resolved.length === 0) {
      return { ok: false, error: 'No valid medicines selected.' };
    }

    const ambLines = resolved.filter((l) => !l.cold);
    const coolLines = resolved.filter((l) => l.cold);
    const isMixed = ambLines.length > 0 && coolLines.length > 0;

    // Derive next RX- number cleanly
    const nums = this.db.prepare('SELECT order_number FROM orders').all();
    let maxNum = 1000;
    for (const row of nums) {
      const m = /^RX-(\d+)/i.exec(row.order_number);
      if (m) {
        const n = Number.parseInt(m[1], 10);
        if (n > maxNum) maxNum = n;
      }
    }
    const nextNum = maxNum + 1;
    const now = Date.now();
    const createdOrders = [];

    this.db.exec('BEGIN');
    try {
      const insOrd = this.db.prepare(`
        INSERT INTO orders (order_number, group_name, category, status, picking_active, created_at)
        VALUES (?, ?, ?, 'open', 0, ?)
      `);
      const insItem = this.db.prepare(
        'INSERT INTO order_items (order_id, product_id, qty, picked_qty) VALUES (?, ?, ?, 0)'
      );
      const insTask = this.db.prepare(
        `INSERT INTO pick_tasks (order_item_id, product_id, location_id, qty, picked_qty, status)
         VALUES (?, ?, ?, ?, 0, 'pending')`
      );

      const createGroupOrder = (orderNumber, lines) => {
        const ordRes = insOrd.run(orderNumber, safeGroup, safeCategory, now);
        const orderId = Number(ordRes.lastInsertRowid);
        for (const l of lines) {
          const itemId = Number(insItem.run(orderId, l.productId, l.qty).lastInsertRowid);
          insTask.run(itemId, l.productId, l.locationId, l.qty);
        }
        createdOrders.push({
          id: orderId,
          orderNumber,
          mode: lines[0].cold ? 'cool' : 'ambient',
          lineCount: lines.length,
        });
      };

      if (ambLines.length > 0) {
        createGroupOrder(`RX-${nextNum}${isMixed ? '-A' : ''}`, ambLines);
      }
      if (coolLines.length > 0) {
        createGroupOrder(`RX-${nextNum}${isMixed ? '-B' : ''}`, coolLines);
      }

      this.db.exec('UPDATE device_meta SET wave_version = wave_version + 1 WHERE id = 1');
      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }

    return {
      ok: true,
      orders: createdOrders,
      itemCount: resolved.length,
      split: isMixed,
    };
  }

  #getOrderBins(orderId) {
    return this.db
      .prepare('SELECT qr_code FROM order_bins WHERE order_id = ? ORDER BY created_at ASC, id ASC')
      .all(orderId)
      .map((r) => r.qr_code);
  }

  assignBin({ orderId, binCode, picker = 'M. Chen', nowMs = Date.now(), bootId = 'web', seq = 0, offline = false }) {
    const code = String(binCode ?? '').trim().toUpperCase();
    if (!code) return { ok: false, error: 'Scan a bin QR code to continue.' };

    const order = this.db.prepare('SELECT * FROM orders WHERE id = ?').get(orderId);
    if (!order) return { ok: false, error: 'Order not found.' };
    if (order.status !== 'open' && order.status !== 'picking') {
      return { ok: false, error: `Order is ${order.status} and cannot be picked.` };
    }

    // 60s stop-resume cooldown check
    if (!order.picking_active && order.stopped_at) {
      const elapsedSec = (nowMs - order.stopped_at) / 1000;
      if (elapsedSec < RESUME_COOLDOWN_SECONDS) {
        const rem = Math.ceil(RESUME_COOLDOWN_SECONDS - elapsedSec);
        return { ok: false, error: `Picking was just stopped — try again in ${rem}s.` };
      }
    }

    const validBin = this.db
      .prepare('SELECT qr_code FROM pick_bins WHERE UPPER(qr_code) = ?')
      .get(code);
    const existingBins = this.#getOrderBins(orderId);
    const isKnownBin = existingBins.some((b) => b.toUpperCase() === code);

    if (!isKnownBin) {
      if (!validBin) {
        return { ok: false, error: `Unknown bin: "${code}". Scan a valid bin QR code.` };
      }
      if (existingBins.length > 0) {
        return {
          ok: false,
          error: `Bin ${code} does not belong to ${order.order_number}. Scan: ${existingBins.join(', ')}.`,
        };
      }

      // Check active order lock & 2-hour post-completion cooldown
      const inUse = this.db
        .prepare(`
          SELECT o.order_number FROM order_bins ob
          JOIN orders o ON o.id = ob.order_id
          WHERE UPPER(ob.qr_code) = ? AND o.id <> ? AND o.status IN ('open', 'picking')
          LIMIT 1
        `)
        .get(code, orderId);
      if (inUse) {
        return { ok: false, error: `Bin ${validBin.qr_code} is already in use by ${inUse.order_number}.` };
      }

      const lastDone = this.db
        .prepare(`
          SELECT MAX(o.completed_at) AS completed_at FROM order_bins ob
          JOIN orders o ON o.id = ob.order_id
          WHERE UPPER(ob.qr_code) = ? AND o.status = 'completed' AND o.completed_at IS NOT NULL
        `)
        .get(code);
      const cooldownMs = BIN_COOLDOWN_MINUTES * 60 * 1000;
      if (lastDone?.completed_at && nowMs - lastDone.completed_at < cooldownMs) {
        const mins = Math.ceil((cooldownMs - (nowMs - lastDone.completed_at)) / 60000);
        return {
          ok: false,
          error: `Bin ${validBin.qr_code} is cooling down after its last pick — ready in ${mins} min.`,
        };
      }
    }

    const resolvedBin = validBin ? validBin.qr_code : code;

    this.db.exec('BEGIN');
    try {
      this.db
        .prepare(`
          UPDATE orders
          SET pick_bin = COALESCE(pick_bin, ?),
              status = CASE WHEN status = 'open' THEN 'picking' ELSE status END,
              picking_active = 1,
              active_picker = ?,
              stopped_at = NULL
          WHERE id = ?
        `)
        .run(resolvedBin, picker, orderId);

      this.db
        .prepare('INSERT OR IGNORE INTO order_bins (order_id, qr_code, created_at) VALUES (?, ?, ?)')
        .run(orderId, resolvedBin, nowMs);

      this.#recordEventInternal({
        bootId,
        seq: seq || nowMs,
        type: 'BIN_CLAIMED',
        orderNumber: order.order_number,
        taskId: 0,
        bin: resolvedBin,
        item: order.order_number,
        barcode: resolvedBin,
        detail: isKnownBin ? 'Resumed order with existing bin' : 'Claimed packing bin to start order',
        picker,
        epochSec: Math.floor(nowMs / 1000),
        uptimeMs: 0,
        offline,
        nowMs,
      });

      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }

    return { ok: true, binCode: resolvedBin, bins: this.#getOrderBins(orderId) };
  }

  addOrderBin({ orderId, binCode, nowMs = Date.now() }) {
    const code = String(binCode ?? '').trim().toUpperCase();
    if (!code) return { ok: false, error: 'Scan a bin QR code to add it.' };

    const order = this.db.prepare('SELECT * FROM orders WHERE id = ?').get(orderId);
    if (!order) return { ok: false, error: 'Order not found.' };
    if (order.status !== 'open' && order.status !== 'picking') {
      return { ok: false, error: `Order is ${order.status}; bins can only be added to active orders.` };
    }

    const existing = this.#getOrderBins(orderId);
    if (existing.some((b) => b.toUpperCase() === code)) {
      return { ok: true, binCode: code, bins: existing };
    }

    const validBin = this.db
      .prepare('SELECT qr_code FROM pick_bins WHERE UPPER(qr_code) = ?')
      .get(code);
    if (!validBin) return { ok: false, error: `Unknown bin: "${code}". Scan a valid bin QR code.` };

    const inUse = this.db
      .prepare(`
        SELECT o.order_number FROM order_bins ob
        JOIN orders o ON o.id = ob.order_id
        WHERE UPPER(ob.qr_code) = ? AND o.id <> ? AND o.status IN ('open', 'picking')
        LIMIT 1
      `)
      .get(code, orderId);
    if (inUse) {
      return { ok: false, error: `Bin ${validBin.qr_code} is already in use by ${inUse.order_number}.` };
    }

    const lastDone = this.db
      .prepare(`
        SELECT MAX(o.completed_at) AS completed_at FROM order_bins ob
        JOIN orders o ON o.id = ob.order_id
        WHERE UPPER(ob.qr_code) = ? AND o.status = 'completed' AND o.completed_at IS NOT NULL
      `)
      .get(code);
    const cooldownMs = BIN_COOLDOWN_MINUTES * 60 * 1000;
    if (lastDone?.completed_at && nowMs - lastDone.completed_at < cooldownMs) {
      const mins = Math.ceil((cooldownMs - (nowMs - lastDone.completed_at)) / 60000);
      return {
        ok: false,
        error: `Bin ${validBin.qr_code} is cooling down after its last pick — ready in ${mins} min.`,
      };
    }

    this.db
      .prepare('INSERT OR IGNORE INTO order_bins (order_id, qr_code, created_at) VALUES (?, ?, ?)')
      .run(orderId, validBin.qr_code, nowMs);
    this.db
      .prepare('UPDATE orders SET pick_bin = COALESCE(pick_bin, ?) WHERE id = ?')
      .run(validBin.qr_code, orderId);

    return { ok: true, binCode: validBin.qr_code, bins: this.#getOrderBins(orderId) };
  }

  stopPicking({ orderId, nowMs = Date.now() }) {
    const order = this.db.prepare('SELECT * FROM orders WHERE id = ?').get(orderId);
    if (!order || (order.status !== 'open' && order.status !== 'picking')) {
      return { ok: false, error: 'Order not found or already completed.' };
    }
    this.db
      .prepare('UPDATE orders SET picking_active = 0, stopped_at = ? WHERE id = ?')
      .run(nowMs, orderId);
    return { ok: true, stoppedAt: new Date(nowMs).toISOString() };
  }

  getPickRun(orderId, mode = null) {
    const order = this.db.prepare('SELECT * FROM orders WHERE id = ?').get(orderId);
    if (!order) return { order: null, tasks: [], bins: [], pickedSerials: [] };

    const rawTasks = this.db
      .prepare(`
        SELECT pt.id, pt.order_item_id, pt.product_id, pt.qty, pt.picked_qty, pt.status, pt.picked_at,
               p.sku, p.gtin, p.name, p.batch_lot, p.expiry_date, p.requires_cold_chain,
               l.zone, l.aisle, l.shelf_no, l.col_no, l.barcode AS location_barcode
        FROM pick_tasks pt
        JOIN order_items oi ON oi.id = pt.order_item_id
        JOIN products p ON p.id = pt.product_id
        JOIN inventory inv ON inv.product_id = p.id
        JOIN locations l ON l.id = inv.location_id
        WHERE oi.order_id = ?
      `)
      .all(orderId);

    const filtered = rawTasks
      .filter((t) => {
        if (mode === 'ambient') return !t.requires_cold_chain;
        if (mode === 'cool') return Boolean(t.requires_cold_chain);
        return true;
      })
      .sort((a, b) => compareLocationBarcode(a.location_barcode, b.location_barcode))
      .map((t) => ({
        id: t.id,
        orderItemId: t.order_item_id,
        productId: t.product_id,
        sku: t.sku,
        gtin: t.gtin,
        name: t.name,
        batchLot: t.batch_lot,
        expiryDate: t.expiry_date,
        requiresColdChain: Boolean(t.requires_cold_chain),
        qty: t.qty,
        pickedQty: t.picked_qty,
        status: t.status,
        locationBarcode: t.location_barcode,
        zone: t.zone,
        pickedAt: t.picked_at,
      }));

    const pickedSerials = this.db
      .prepare('SELECT serial FROM picked_units WHERE order_id = ? ORDER BY picked_at ASC, id ASC')
      .all(orderId)
      .map((r) => r.serial);

    return {
      order: {
        id: order.id,
        orderNumber: order.order_number,
        groupName: order.group_name,
        category: order.category,
        status: order.status,
        pickBin: order.pick_bin,
        pickingActive: Boolean(order.picking_active),
        activePicker: order.active_picker || '',
        stoppedAtMs: order.stopped_at,
      },
      tasks: filtered,
      bins: this.#getOrderBins(orderId),
      pickedSerials,
    };
  }

  confirmPick({
    taskId,
    scannedLocation,
    scannedSku,
    gtin = null,
    batch = null,
    expiry = null,
    serial = null,
    picker = 'M. Chen',
    nowMs = Date.now(),
    bootId = 'web',
    seq = 0,
    epochSec = 0,
    uptimeMs = 0,
    offline = false,
  }) {
    const loc = String(scannedLocation ?? '').trim().toUpperCase();
    const rawScan = String(scannedSku ?? '').trim();

    let resolvedGtin = gtin ? String(gtin).trim().toUpperCase() : null;
    let resolvedBatch = batch ? String(batch).trim() : null;
    let resolvedExpiry = expiry ? String(expiry).trim() : null;
    let resolvedSerial = serial ? String(serial).trim() : null;

    if (!resolvedGtin && looksLikeGs1(rawScan)) {
      const parsed = parseGs1(rawScan);
      if (parsed) {
        resolvedGtin = parsed.gtin;
        resolvedBatch = parsed.batch;
        resolvedExpiry = parsed.expiry;
        resolvedSerial = parsed.serial;
      } else {
        return { ok: false, error: 'Could not read the GS1 pack data — rescan the pack.' };
      }
    }

    const task = this.db
      .prepare(`
        SELECT pt.id, pt.status, pt.qty, pt.picked_qty, pt.order_item_id, pt.product_id,
               p.sku, p.gtin, p.name, l.barcode AS location_barcode,
               o.id AS order_id, o.order_number
        FROM pick_tasks pt
        JOIN products p ON p.id = pt.product_id
        JOIN inventory inv ON inv.product_id = p.id
        JOIN locations l ON l.id = inv.location_id
        JOIN order_items oi ON oi.id = pt.order_item_id
        JOIN orders o ON o.id = oi.order_id
        WHERE pt.id = ?
      `)
      .get(taskId);

    if (!task) return { ok: false, error: 'Pick task not found.' };
    if (task.status === 'picked') return { ok: false, error: 'Task already picked.' };
    if (task.status === 'empty') return { ok: false, error: 'Task was marked box empty.' };
    if (task.picked_qty >= task.qty) return { ok: false, error: 'Line is already complete.' };

    const logWrong = (reason) => {
      this.#recordEventInternal({
        bootId,
        seq: seq || nowMs,
        type: 'WRONG_SCAN',
        orderNumber: task.order_number,
        taskId: task.id,
        bin: task.location_barcode,
        item: task.name,
        barcode: rawScan || resolvedGtin || loc,
        detail: reason,
        picker,
        epochSec: epochSec > 1700000000 ? epochSec : Math.floor(nowMs / 1000),
        uptimeMs,
        offline,
        nowMs,
      });
      return { ok: false, error: reason };
    };

    if (loc && loc !== task.location_barcode.toUpperCase()) {
      return logWrong(`Location mismatch: expected ${task.location_barcode}, scanned ${loc}.`);
    }

    if (resolvedGtin) {
      if (resolvedGtin !== task.gtin.toUpperCase()) {
        return logWrong(`Wrong product: pack GTIN ${resolvedGtin} does not match ${task.sku}.`);
      }
      if (!resolvedExpiry || isExpired(resolvedExpiry, nowMs)) {
        return logWrong(`Expired pack: expiry ${resolvedExpiry || 'unknown'} is in the past.`);
      }
      const dup = this.db
        .prepare('SELECT 1 FROM picked_units WHERE order_id = ? AND serial = ?')
        .get(task.order_id, resolvedSerial);
      if (dup) {
        return logWrong(`Serial ${resolvedSerial} was already scanned on ${task.order_number}.`);
      }
    } else {
      if (rawScan.toUpperCase() !== task.sku.toUpperCase()) {
        return logWrong(`SKU mismatch: expected ${task.sku}, scanned ${rawScan}.`);
      }
    }

    const nextPicked = task.picked_qty + 1;
    const taskDone = nextPicked >= task.qty;
    const nextStatus = taskDone ? 'picked' : 'pending';
    let orderStatus = 'picking';

    this.db.exec('BEGIN');
    try {
      this.db
        .prepare(`
          UPDATE pick_tasks
          SET picked_qty = ?, status = ?, picker = ?, picked_at = CASE WHEN ? THEN ? ELSE picked_at END
          WHERE id = ?
        `)
        .run(nextPicked, nextStatus, picker, taskDone ? 1 : 0, nowMs, task.id);

      this.db
        .prepare('UPDATE order_items SET picked_qty = picked_qty + 1 WHERE id = ?')
        .run(task.order_item_id);

      this.db
        .prepare('UPDATE inventory SET qty = MAX(0, qty - 1) WHERE product_id = ?')
        .run(task.product_id);

      if (resolvedGtin && resolvedSerial) {
        this.db
          .prepare(`
            INSERT OR IGNORE INTO picked_units (order_id, task_id, gtin, batch, expiry_date, serial, picked_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
          `)
          .run(task.order_id, task.id, resolvedGtin, resolvedBatch || '', resolvedExpiry, resolvedSerial, nowMs);
      }

      const detail = resolvedSerial
        ? `Qty ${nextPicked}/${task.qty} · GS1 ${resolvedSerial} (exp ${resolvedExpiry})`
        : `Qty ${nextPicked}/${task.qty}${taskDone ? ' (Line DONE)' : ''}`;

      this.#recordEventInternal({
        bootId,
        seq: seq || nowMs,
        type: 'PICKED',
        orderNumber: task.order_number,
        taskId: task.id,
        bin: task.location_barcode,
        item: task.name,
        barcode: resolvedSerial || rawScan || task.sku,
        detail,
        picker,
        epochSec: epochSec > 1700000000 ? epochSec : Math.floor(nowMs / 1000),
        uptimeMs,
        offline,
        nowMs,
      });

      this.db
        .prepare('UPDATE device_meta SET last_scanned = ? WHERE id = 1')
        .run(resolvedSerial || rawScan || task.sku);

      const rem = this.db
        .prepare(`
          SELECT COUNT(*) AS cnt FROM pick_tasks pt
          JOIN order_items oi ON oi.id = pt.order_item_id
          WHERE oi.order_id = ? AND pt.status = 'pending'
        `)
        .get(task.order_id);

      if ((rem?.cnt ?? 0) === 0) {
        orderStatus = 'completed';
        this.db
          .prepare(`
            UPDATE orders
            SET status = 'completed', picking_active = 0, active_picker = ?, completed_at = COALESCE(completed_at, ?)
            WHERE id = ?
          `)
          .run(picker, nowMs, task.order_id);

        this.#recordEventInternal({
          bootId,
          seq: (seq || nowMs) + 100000,
          type: 'ORDER_DONE',
          orderNumber: task.order_number,
          taskId: task.id,
          bin: task.location_barcode,
          item: task.order_number,
          barcode: task.order_number,
          detail: 'All lines completed — order moved to Completed Picks',
          picker,
          epochSec: epochSec > 1700000000 ? epochSec : Math.floor(nowMs / 1000),
          uptimeMs,
          offline,
          nowMs,
        });
      } else {
        this.db
          .prepare(`
            UPDATE orders
            SET status = 'picking', picking_active = 1, active_picker = ?, stopped_at = NULL
            WHERE id = ? AND status <> 'completed'
          `)
          .run(picker, task.order_id);
      }

      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }

    return {
      ok: true,
      orderId: task.order_id,
      orderStatus,
      taskDone,
      remainingUnits: task.qty - nextPicked,
      pickedUnits: nextPicked,
      qty: task.qty,
    };
  }

  skipTask({
    taskId,
    picker = 'M. Chen',
    nowMs = Date.now(),
    bootId = 'web',
    seq = 0,
    epochSec = 0,
    uptimeMs = 0,
    offline = false,
  }) {
    const task = this.db
      .prepare(`
        SELECT pt.id, pt.status, pt.product_id, p.sku, p.name, l.barcode AS location_barcode,
               o.id AS order_id, o.order_number
        FROM pick_tasks pt
        JOIN products p ON p.id = pt.product_id
        JOIN inventory inv ON inv.product_id = p.id
        JOIN locations l ON l.id = inv.location_id
        JOIN order_items oi ON oi.id = pt.order_item_id
        JOIN orders o ON o.id = oi.order_id
        WHERE pt.id = ?
      `)
      .get(taskId);

    if (!task) return { ok: false, error: 'Pick task not found.' };
    if (task.status !== 'pending') return { ok: false, error: `Task is already ${task.status}.` };

    let orderStatus = 'picking';
    this.db.exec('BEGIN');
    try {
      this.db
        .prepare(`UPDATE pick_tasks SET status = 'empty', picker = ?, picked_at = ? WHERE id = ?`)
        .run(picker, nowMs, task.id);

      this.#recordEventInternal({
        bootId,
        seq: seq || nowMs,
        type: 'EMPTY_BIN',
        orderNumber: task.order_number,
        taskId: task.id,
        bin: task.location_barcode,
        item: task.name,
        barcode: task.sku,
        detail: 'Box empty — shorted line & flagged for replenishment',
        picker,
        epochSec: epochSec > 1700000000 ? epochSec : Math.floor(nowMs / 1000),
        uptimeMs,
        offline,
        nowMs,
      });

      const rem = this.db
        .prepare(`
          SELECT COUNT(*) AS cnt FROM pick_tasks pt
          JOIN order_items oi ON oi.id = pt.order_item_id
          WHERE oi.order_id = ? AND pt.status = 'pending'
        `)
        .get(task.order_id);

      if ((rem?.cnt ?? 0) === 0) {
        orderStatus = 'completed';
        this.db
          .prepare(`
            UPDATE orders
            SET status = 'completed', picking_active = 0, completed_at = COALESCE(completed_at, ?)
            WHERE id = ?
          `)
          .run(nowMs, task.order_id);
      }

      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }

    return { ok: true, orderId: task.order_id, orderStatus };
  }

  #recordEventInternal({
    bootId,
    seq,
    type,
    orderNumber,
    taskId,
    bin,
    item,
    barcode,
    detail,
    picker,
    epochSec,
    uptimeMs,
    offline,
    nowMs,
  }) {
    const res = this.db
      .prepare(`
        INSERT OR IGNORE INTO scan_events
          (boot_id, seq, type, order_number, task_id, bin, item, barcode, detail, picker, epoch_sec, uptime_ms, offline, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `)
      .run(
        String(bootId || 'web'),
        Number(seq || 0),
        String(type || 'WRONG_SCAN'),
        String(orderNumber || ''),
        Number(taskId || 0),
        String(bin || '-'),
        String(item || ''),
        String(barcode || ''),
        String(detail || ''),
        String(picker || ''),
        Number(epochSec || Math.floor(nowMs / 1000)),
        Number(uptimeMs || 0),
        offline ? 1 : 0,
        nowMs
      );
    return res.changes > 0;
  }

  clearLogs() {
    this.db.exec('DELETE FROM scan_events');
    this.db.exec('UPDATE device_meta SET last_burst_count = 0 WHERE id = 1');
  }

  /**
   * Bi-directional ESP32-S3 Wristband Sync:
   * - Reconciles offline-cached actions & events idempotently via (bootId, seq)
   * - Returns compact pipe-delimited snapshots for employees, bins, open orders, and active order tasks
   */
  handleDeviceSync(payload, nowMs = Date.now()) {
    const bootId = String(payload.bootId || 'esp32');
    const activePicker = String(payload.activePicker || '');
    const activeMode = String(payload.activeMode || '');
    const activeOrderId = Number(payload.activeOrderId || 0);
    const newEvents = Array.isArray(payload.newEvents) ? payload.newEvents : [];

    let insertedOffline = 0;
    let processedCount = 0;

    for (const ev of newEvents) {
      const seq = Number(ev.seq || 0);
      const exists = this.db
        .prepare('SELECT 1 FROM scan_events WHERE boot_id = ? AND seq = ?')
        .get(bootId, seq);
      if (exists) continue;

      const isOffline = Boolean(ev.offline);
      const type = String(ev.type || 'WRONG_SCAN').toUpperCase();
      const picker = String(ev.picker || activePicker || 'Wristband');
      const evEpoch = Number(ev.epochSec || 0);
      const evUptime = Number(ev.uptimeMs || 0);

      if (type === 'BIN_CLAIMED' && Number(ev.orderId) > 0 && ev.bin) {
        const res = this.assignBin({
          orderId: Number(ev.orderId),
          binCode: ev.bin,
          picker,
          nowMs,
          bootId,
          seq,
          offline: isOffline,
        });
        if (!res.ok) {
          this.#recordEventInternal({
            bootId,
            seq,
            type: 'WRONG_SCAN',
            orderNumber: ev.orderNumber || '',
            taskId: 0,
            bin: ev.bin || '-',
            item: 'Bin Claim Rejected',
            barcode: ev.barcode || ev.bin || '',
            detail: res.error,
            picker,
            epochSec: evEpoch,
            uptimeMs: evUptime,
            offline: isOffline,
            nowMs,
          });
        }
      } else if (type === 'PICKED' && Number(ev.taskId) > 0) {
        this.confirmPick({
          taskId: Number(ev.taskId),
          scannedLocation: ev.bin || '',
          scannedSku: ev.barcode || '',
          gtin: ev.gtin || null,
          batch: ev.batch || null,
          expiry: ev.expiry || null,
          serial: ev.serial || null,
          picker,
          nowMs,
          bootId,
          seq,
          epochSec: evEpoch,
          uptimeMs: evUptime,
          offline: isOffline,
        });
      } else if (type === 'EMPTY_BIN' && Number(ev.taskId) > 0) {
        this.skipTask({
          taskId: Number(ev.taskId),
          picker,
          nowMs,
          bootId,
          seq,
          epochSec: evEpoch,
          uptimeMs: evUptime,
          offline: isOffline,
        });
      } else if (type === 'STOP_PICKING' && Number(ev.orderId) > 0) {
        this.stopPicking({ orderId: Number(ev.orderId), nowMs });
        this.#recordEventInternal({
          bootId,
          seq,
          type: 'STOP_PICKING',
          orderNumber: ev.orderNumber || '',
          taskId: 0,
          bin: ev.bin || '-',
          item: ev.orderNumber || 'Order',
          barcode: ev.barcode || '',
          detail: ev.detail || 'Stopped picking on wristband',
          picker,
          epochSec: evEpoch,
          uptimeMs: evUptime,
          offline: isOffline,
          nowMs,
        });
      } else {
        this.#recordEventInternal({
          bootId,
          seq,
          type,
          orderNumber: ev.orderNumber || '',
          taskId: Number(ev.taskId || 0),
          bin: ev.bin || '-',
          item: ev.item || '',
          barcode: ev.barcode || '',
          detail: ev.detail || '',
          picker,
          epochSec: evEpoch,
          uptimeMs: evUptime,
          offline: isOffline,
          nowMs,
        });
      }

      processedCount++;
      if (isOffline) insertedOffline++;
    }

    const meta = this.db.prepare('SELECT * FROM device_meta WHERE id = 1').get();
    const activeOrderRow = activeOrderId
      ? this.db.prepare('SELECT order_number FROM orders WHERE id = ?').get(activeOrderId)
      : null;

    this.db
      .prepare(`
        UPDATE device_meta
        SET last_seen_ms = ?,
            uptime_ms = ?,
            ap_ip = ?,
            sta_ip = ?,
            active_picker = ?,
            active_mode = ?,
            active_order_id = ?,
            active_order_number = ?,
            last_scanned = CASE WHEN ? <> '' THEN ? ELSE last_scanned END,
            last_burst_count = CASE WHEN ? > 0 THEN ? ELSE last_burst_count END,
            last_burst_id = CASE WHEN ? > 0 THEN last_burst_id + 1 ELSE last_burst_id END
        WHERE id = 1
      `)
      .run(
        nowMs,
        Number(payload.uptimeMs || 0),
        String(payload.apIp || '192.168.4.1'),
        String(payload.staIp || ''),
        activePicker,
        activeMode,
        activeOrderId,
        activeOrderRow?.order_number || '',
        String(payload.lastScanned || ''),
        String(payload.lastScanned || ''),
        insertedOffline,
        insertedOffline,
        insertedOffline
      );

    // Compact pipe-delimited snapshots for ESP32 LittleFS caching
    const employeesPipe = this.getEmployees()
      .map((e) => `${sanitizePipe(e.code)}|${sanitizePipe(e.name)}`)
      .join('\n');

    // Only send currently AVAILABLE bins so wristband immediately rejects cooling-down/in-use totes
    const binsPipe = this.getPackingBinsStatus(nowMs)
      .filter((b) => b.status === 'available')
      .map((b) => sanitizePipe(b.qrCode))
      .join('\n');

    const allQueue = this.#buildActiveOrdersList(null, nowMs);
    const ordersPipe = allQueue
      .map((o) =>
        [
          o.id,
          sanitizePipe(o.orderNumber),
          sanitizePipe(o.groupName),
          sanitizePipe(o.category),
          o.mode,
          o.totalQty,
          o.pickedQty,
          sanitizePipe(o.bins.join(',')),
          o.pickingActive ? '1' : '0',
        ].join('|')
      )
      .join('\n');

    let activeTasksPipe = '';
    let activeOrderBins = '';
    let activePickedSerials = '';
    if (activeOrderId > 0) {
      const run = this.getPickRun(activeOrderId);
      activeOrderBins = run.bins.join(',');
      activePickedSerials = run.pickedSerials.join(',');
      activeTasksPipe = run.tasks
        .map((t) =>
          [
            t.id,
            sanitizePipe(t.locationBarcode),
            sanitizePipe(t.sku),
            sanitizePipe(t.gtin),
            sanitizePipe(t.name),
            t.qty,
            t.pickedQty,
            sanitizePipe(t.status),
            sanitizePipe(t.batchLot),
            sanitizePipe(t.expiryDate),
          ].join('|')
        )
        .join('\n');
    }

    return {
      ok: true,
      serverEpochSec: Math.floor(nowMs / 1000),
      todayIso: todayIsoDate(nowMs),
      waveVersion: meta.wave_version,
      processedEvents: processedCount,
      employeesPipe,
      binsPipe,
      ordersPipe,
      activeOrderId,
      activeOrderBins,
      activePickedSerials,
      activeTasksPipe,
    };
  }

  #buildActiveOrdersList(modeFilter, nowMs) {
    const orders = this.db
      .prepare(`
        SELECT o.id, o.order_number, o.group_name, o.category, o.status, o.pick_bin,
               o.picking_active, o.active_picker, o.stopped_at, o.created_at,
               COUNT(oi.id) AS item_count,
               SUM(CASE WHEN oi.picked_qty >= oi.qty THEN 1 ELSE 0 END) AS picked_lines,
               COALESCE(SUM(oi.qty), 0) AS total_qty,
               COALESCE(SUM(oi.picked_qty), 0) AS picked_qty,
               MAX(p.requires_cold_chain) AS is_cold
        FROM orders o
        LEFT JOIN order_items oi ON oi.order_id = o.id
        LEFT JOIN products p ON p.id = oi.product_id
        WHERE o.status IN ('open', 'picking')
        GROUP BY o.id
      `)
      .all();

    return orders
      .map((o) => {
        const orderMode = o.is_cold ? 'cool' : 'ambient';
        const cooldownRemainingSec =
          !o.picking_active && o.stopped_at
            ? Math.max(0, Math.ceil(RESUME_COOLDOWN_SECONDS - (nowMs - o.stopped_at) / 1000))
            : 0;
        return {
          id: o.id,
          orderNumber: o.order_number,
          groupName: o.group_name,
          category: o.category,
          mode: orderMode,
          status: o.status,
          pickBin: o.pick_bin,
          bins: this.#getOrderBins(o.id),
          pickingActive: Boolean(o.picking_active),
          activePicker: o.active_picker || '',
          stoppedAtMs: o.stopped_at,
          cooldownRemainingSec,
          createdAtMs: o.created_at,
          itemCount: o.item_count,
          pickedLines: o.picked_lines || 0,
          totalQty: o.total_qty,
          pickedQty: o.picked_qty,
        };
      })
      .filter((o) => (!modeFilter ? true : o.mode === modeFilter))
      .sort((a, b) => {
        const pDiff =
          orderPriorityRank(a.groupName, a.category) -
          orderPriorityRank(b.groupName, b.category);
        if (pDiff !== 0) return pDiff;
        if (a.pickingActive !== b.pickingActive) return a.pickingActive ? 1 : -1;
        return a.createdAtMs - b.createdAtMs;
      });
  }

  #buildCompletedOrders() {
    const orders = this.db
      .prepare(`
        SELECT o.id, o.order_number, o.group_name, o.category, o.pick_bin,
               o.active_picker, o.created_at, o.completed_at,
               COUNT(oi.id) AS item_count,
               COALESCE(SUM(oi.qty), 0) AS total_qty,
               COALESCE(SUM(oi.picked_qty), 0) AS picked_qty,
               SUM(CASE WHEN oi.picked_qty < oi.qty THEN 1 ELSE 0 END) AS short_lines,
               MAX(p.requires_cold_chain) AS is_cold
        FROM orders o
        LEFT JOIN order_items oi ON oi.order_id = o.id
        LEFT JOIN products p ON p.id = oi.product_id
        WHERE o.status = 'completed'
        GROUP BY o.id
        ORDER BY o.completed_at DESC
        LIMIT 50
      `)
      .all();

    const getPacks = this.db.prepare(
      'SELECT serial, batch, expiry_date AS expiry, gtin FROM picked_units WHERE order_id = ? ORDER BY picked_at ASC'
    );

    return orders.map((o) => ({
      id: o.id,
      orderNumber: o.order_number,
      groupName: o.group_name,
      category: o.category,
      mode: o.is_cold ? 'cool' : 'ambient',
      pickBin: o.pick_bin,
      bins: this.#getOrderBins(o.id),
      picker: o.active_picker || '',
      createdAtMs: o.created_at,
      completedAtMs: o.completed_at || o.created_at,
      itemCount: o.item_count,
      totalQty: o.total_qty,
      pickedQty: o.picked_qty,
      notPickedQty: Math.max(0, o.total_qty - o.picked_qty),
      shortLines: o.short_lines || 0,
      packs: getPacks.all(o.id),
    }));
  }

  #buildHourlyProductivity(nowMs = Date.now(), hours = 8) {
    const buckets = [];
    const currentHourStart = new Date(nowMs);
    currentHourStart.setMinutes(0, 0, 0);
    const startMs = currentHourStart.getTime() - (hours - 1) * 3600 * 1000;

    for (let i = 0; i < hours; i++) {
      const bucketStart = startMs + i * 3600 * 1000;
      const d = new Date(bucketStart);
      buckets.push({
        hourStartMs: bucketStart,
        hourLabel: `${String(d.getHours()).padStart(2, '0')}:00`,
        unitsPicked: 0,
        ordersCompleted: 0,
        wrongScans: 0,
      });
    }

    const recentEvents = this.db
      .prepare('SELECT type, epoch_sec, created_at FROM scan_events WHERE created_at >= ?')
      .all(startMs);

    for (const ev of recentEvents) {
      const tsMs = ev.epoch_sec > 1700000000 ? ev.epoch_sec * 1000 : ev.created_at;
      const idx = Math.floor((tsMs - startMs) / (3600 * 1000));
      if (idx >= 0 && idx < buckets.length) {
        if (ev.type === 'PICKED') buckets[idx].unitsPicked++;
        else if (ev.type === 'ORDER_DONE') buckets[idx].ordersCompleted++;
        else if (ev.type === 'WRONG_SCAN') buckets[idx].wrongScans++;
      }
    }

    return buckets;
  }

  getMonitorSnapshot({ mode = null, heartbeatTimeoutMs = 8000, nowMs = Date.now() } = {}) {
    const meta = this.db.prepare('SELECT * FROM device_meta WHERE id = 1').get();
    const hasSeen = meta.last_seen_ms > 0;
    const ageMs = hasSeen ? Math.max(0, nowMs - meta.last_seen_ms) : null;
    const deviceConnected = hasSeen && ageMs <= heartbeatTimeoutMs;

    const allActiveOrders = this.#buildActiveOrdersList(mode, nowMs);
    const ongoingOrders = allActiveOrders.filter((o) => o.pickingActive);
    const completedOrders = this.#buildCompletedOrders();
    const inventory = this.getProducts();
    const bins = this.getPackingBinsStatus(nowMs);
    const productivity = this.#buildHourlyProductivity(nowMs, 8);

    // Newest-first so live wristband scans always appear at the top of the Audit Log
    const events = this.db
      .prepare('SELECT * FROM scan_events ORDER BY id DESC LIMIT 200')
      .all()
      .map((r) => ({
        type: r.type,
        orderNumber: r.order_number,
        taskId: String(r.task_id),
        bin: r.bin,
        item: r.item,
        barcode: r.barcode,
        detail: r.detail,
        picker: r.picker,
        epochSec: r.epoch_sec,
        uptimeMs: r.uptime_ms,
        offline: Boolean(r.offline),
      }));

    const unitsPickedToday = productivity.reduce((sum, b) => sum + b.unitsPicked, 0);
    const activeHours = Math.max(1, productivity.filter((b) => b.unitsPicked > 0).length);
    const avgUnitsPerHour = Math.round(unitsPickedToday / activeHours);
    const currentHourUnits = productivity[productivity.length - 1]?.unitsPicked ?? 0;
    const emptyBinsFlagged = events.filter((e) => e.type === 'EMPTY_BIN').length;
    const lowStockCount = inventory.filter((p) => p.isLowStock || p.isExpired).length;

    return {
      serverMode: 'cloud',
      todayIso: todayIsoDate(nowMs),
      device: {
        connected: deviceConnected,
        lastSeenSecAgo: ageMs === null ? null : Math.floor(ageMs / 1000),
        activePicker: meta.active_picker || '',
        activeMode: meta.active_mode || '',
        activeOrderId: meta.active_order_id || 0,
        activeOrderNumber: meta.active_order_number || '',
        lastScanned: meta.last_scanned || '',
        apIp: meta.ap_ip || '192.168.4.1',
        staIp: meta.sta_ip || '',
        uptimeMs: meta.uptime_ms || 0,
        syncedEventsCount: meta.last_burst_count || 0,
        lastSyncBurstId: meta.last_burst_id || 0,
      },
      kpis: {
        openOrders: allActiveOrders.filter((o) => !o.pickingActive).length,
        ongoingOrders: ongoingOrders.length,
        completedOrders: completedOrders.length,
        unitsPickedToday,
        avgUnitsPerHour,
        currentHourUnits,
        lowStockCount,
        emptyBinsFlagged,
      },
      orderQueue: allActiveOrders,
      ongoingOrders,
      completedOrders,
      inventory,
      bins,
      productivity,
      events,
    };
  }

  close() {
    this.db.close();
  }
}
