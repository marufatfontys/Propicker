import fs from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

const DEFAULT_DEMO_WAVE = [
  { id: 'T-101', bin: 'A-01-04', item: 'M8 Hex Bolt Pack', barcode: 'SKU-1001', qtyReq: 2, qtyPicked: 0, status: 'PENDING' },
  { id: 'T-102', bin: 'A-02-11', item: '24V Proximity Sensor', barcode: 'SKU-2044', qtyReq: 1, qtyPicked: 0, status: 'PENDING' },
  { id: 'T-103', bin: 'B-04-02', item: 'NEMA17 Stepper Cable', barcode: 'SKU-3090', qtyReq: 3, qtyPicked: 0, status: 'PENDING' },
  { id: 'T-104', bin: 'C-01-09', item: 'DIN Rail Terminal 10x', barcode: 'SKU-4120', qtyReq: 2, qtyPicked: 0, status: 'PENDING' },
];

export function sanitizePipeField(raw) {
  return String(raw ?? '')
    .replaceAll('|', '/')
    .replaceAll('\r', ' ')
    .replaceAll('\n', ' ')
    .trim();
}

export function tasksToPipePayload(tasks) {
  return tasks
    .map((t) =>
      [
        sanitizePipeField(t.id),
        sanitizePipeField(t.bin),
        sanitizePipeField(t.item),
        sanitizePipeField(t.barcode),
        Math.max(1, Number(t.qtyReq) || 1),
        Math.max(0, Number(t.qtyPicked) || 0),
        sanitizePipeField(t.status || 'PENDING'),
      ].join('|')
    )
    .join('\n');
}

export function parsePipeTasks(payload) {
  const lines = String(payload ?? '').split(/\r?\n/);
  const out = [];
  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const parts = line.split('|').map((p) => p.trim());
    if (parts.length < 4) continue;
    const barcode = parts[3];
    if (!barcode) continue;

    const qtyReq = Math.max(1, Number.parseInt(parts[4] || '1', 10) || 1);
    const rawPicked = Math.max(0, Number.parseInt(parts[5] || '0', 10) || 0);
    const qtyPicked = Math.min(rawPicked, qtyReq);
    const status = (parts[6] || 'PENDING').toUpperCase();

    out.push({
      id: parts[0] || `T-${out.length + 101}`,
      bin: parts[1] || 'UNASSIGNED',
      item: parts[2] || 'Unnamed Item',
      barcode,
      qtyReq,
      qtyPicked,
      status,
    });
    if (out.length >= 40) break;
  }
  return out;
}

export class PickerDatabase {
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
      CREATE TABLE IF NOT EXISTS tasks (
        position INTEGER NOT NULL,
        id TEXT PRIMARY KEY,
        bin TEXT NOT NULL,
        item TEXT NOT NULL,
        barcode TEXT NOT NULL,
        qty_req INTEGER NOT NULL,
        qty_picked INTEGER NOT NULL,
        status TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        boot_id TEXT NOT NULL,
        seq INTEGER NOT NULL,
        type TEXT NOT NULL,
        task_id TEXT NOT NULL,
        bin TEXT NOT NULL,
        item TEXT NOT NULL,
        barcode TEXT NOT NULL,
        detail TEXT NOT NULL,
        epoch_sec INTEGER NOT NULL,
        uptime_ms INTEGER NOT NULL,
        offline INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        UNIQUE(boot_id, seq)
      );

      CREATE TABLE IF NOT EXISTS device_meta (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        wave_version INTEGER NOT NULL DEFAULT 1,
        current_index INTEGER NOT NULL DEFAULT 0,
        last_scanned TEXT NOT NULL DEFAULT '',
        last_seen_ms INTEGER NOT NULL DEFAULT 0,
        uptime_ms INTEGER NOT NULL DEFAULT 0,
        ap_ip TEXT NOT NULL DEFAULT '192.168.4.1',
        sta_ip TEXT NOT NULL DEFAULT '',
        last_burst_count INTEGER NOT NULL DEFAULT 0,
        last_burst_id INTEGER NOT NULL DEFAULT 0
      );
    `);

    const metaExists = this.db.prepare('SELECT id FROM device_meta WHERE id = 1').get();
    if (!metaExists) {
      this.db.prepare('INSERT INTO device_meta (id) VALUES (1)').run();
      this.#seedDefaultTasks();
    }
  }

  #seedDefaultTasks() {
    const insert = this.db.prepare(`
      INSERT INTO tasks (position, id, bin, item, barcode, qty_req, qty_picked, status)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `);
    DEFAULT_DEMO_WAVE.forEach((t, idx) => {
      insert.run(idx, t.id, t.bin, t.item, t.barcode, t.qtyReq, t.qtyPicked, t.status);
    });
  }

  getMeta() {
    return this.db.prepare('SELECT * FROM device_meta WHERE id = 1').get();
  }

  getTasks() {
    const rows = this.db.prepare('SELECT * FROM tasks ORDER BY position ASC').all();
    return rows.map((r) => ({
      id: r.id,
      bin: r.bin,
      item: r.item,
      barcode: r.barcode,
      qtyReq: r.qty_req,
      qtyPicked: r.qty_picked,
      status: r.status,
    }));
  }

  getEvents(limit = 200) {
    const rows = this.db
      .prepare('SELECT * FROM events ORDER BY id DESC LIMIT ?')
      .all(limit)
      .reverse();
    return rows.map((r) => ({
      type: r.type,
      taskId: r.task_id,
      bin: r.bin,
      item: r.item,
      barcode: r.barcode,
      detail: r.detail,
      epochSec: r.epoch_sec,
      uptimeMs: r.uptime_ms,
      offline: Boolean(r.offline),
    }));
  }

  replaceTasks(tasks) {
    const firstPending = tasks.findIndex((t) => t.status === 'PENDING');
    const nextIndex = firstPending >= 0 ? firstPending : 0;

    this.db.exec('BEGIN');
    try {
      this.db.exec('DELETE FROM tasks');
      const insert = this.db.prepare(`
        INSERT INTO tasks (position, id, bin, item, barcode, qty_req, qty_picked, status)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      `);
      tasks.forEach((t, idx) => {
        insert.run(
          idx,
          sanitizePipeField(t.id || `T-${idx + 101}`),
          sanitizePipeField(t.bin || 'UNASSIGNED'),
          sanitizePipeField(t.item || 'Unnamed Item'),
          sanitizePipeField(t.barcode),
          Math.max(1, Number(t.qtyReq) || 1),
          Math.max(0, Number(t.qtyPicked) || 0),
          sanitizePipeField(t.status || 'PENDING').toUpperCase()
        );
      });

      this.db
        .prepare(
          `UPDATE device_meta
           SET wave_version = wave_version + 1,
               current_index = ?
           WHERE id = 1`
        )
        .run(nextIndex);
      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }
    return this.getMeta().wave_version;
  }

  resetWave() {
    this.db.exec('BEGIN');
    try {
      this.db.exec(`UPDATE tasks SET qty_picked = 0, status = 'PENDING'`);
      this.db.exec(`
        UPDATE device_meta
        SET wave_version = wave_version + 1,
            current_index = 0,
            last_scanned = ''
        WHERE id = 1
      `);
      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }
    return this.getMeta().wave_version;
  }

  clearLogs() {
    this.db.exec('BEGIN');
    try {
      this.db.exec('DELETE FROM events');
      this.db.exec('UPDATE device_meta SET last_burst_count = 0 WHERE id = 1');
      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }
  }

  /**
   * Handles periodic + reconnect burst sync from the ESP32-S3 wristband.
   * Deduplicates events by (bootId, seq) and reconciles waveVersion conflicts cleanly.
   */
  handleDeviceSync(payload, nowMs = Date.now()) {
    const meta = this.getMeta();
    const serverWaveVersion = meta.wave_version;
    const deviceWaveVersion = Number(payload.waveVersion ?? 0);
    const bootId = String(payload.bootId || 'esp32-default');
    const newEvents = Array.isArray(payload.newEvents) ? payload.newEvents : [];

    let insertedTotal = 0;
    let insertedOffline = 0;

    this.db.exec('BEGIN');
    try {
      const insertEvent = this.db.prepare(`
        INSERT OR IGNORE INTO events
          (boot_id, seq, type, task_id, bin, item, barcode, detail, epoch_sec, uptime_ms, offline, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `);

      for (const ev of newEvents) {
        const seq = Number(ev.seq ?? 0);
        const rawEpoch = Number(ev.epochSec ?? 0);
        const resolvedEpoch = rawEpoch > 1700000000 ? rawEpoch : Math.floor(nowMs / 1000);
        const isOffline = Boolean(ev.offline);

        const res = insertEvent.run(
          bootId,
          seq,
          String(ev.type || 'WRONG_SCAN'),
          String(ev.taskId || ''),
          String(ev.bin || '-'),
          String(ev.item || ''),
          String(ev.barcode || ''),
          String(ev.detail || ''),
          resolvedEpoch,
          Math.max(0, Number(ev.uptimeMs) || 0),
          isOffline ? 1 : 0,
          nowMs
        );
        if (res.changes > 0) {
          insertedTotal++;
          if (isOffline) insertedOffline++;
        }
      }

      // If device is on the current waveVersion, accept its picking progress as authoritative.
      const deviceTasks = Array.isArray(payload.tasks) ? payload.tasks : [];
      const waveMatches = deviceWaveVersion === serverWaveVersion;
      if (waveMatches && deviceTasks.length > 0) {
        const updateTask = this.db.prepare(`
          UPDATE tasks
          SET qty_picked = ?, status = ?
          WHERE id = ?
        `);
        for (const t of deviceTasks) {
          updateTask.run(
            Math.max(0, Number(t.qtyPicked) || 0),
            String(t.status || 'PENDING').toUpperCase(),
            String(t.id || '')
          );
        }
      }

      const nextBurstCount = insertedOffline > 0 ? insertedOffline : meta.last_burst_count;
      const nextBurstId = insertedOffline > 0 ? meta.last_burst_id + 1 : meta.last_burst_id;
      const nextCurrentIndex = waveMatches
        ? Math.max(0, Number(payload.currentIndex ?? meta.current_index))
        : meta.current_index;
      const nextLastScanned =
        typeof payload.lastScanned === 'string' && payload.lastScanned.length > 0
          ? payload.lastScanned
          : meta.last_scanned;

      this.db
        .prepare(
          `UPDATE device_meta
           SET last_seen_ms = ?,
               uptime_ms = ?,
               ap_ip = ?,
               sta_ip = ?,
               current_index = ?,
               last_scanned = ?,
               last_burst_count = ?,
               last_burst_id = ?
           WHERE id = 1`
        )
        .run(
          nowMs,
          Math.max(0, Number(payload.uptimeMs) || 0),
          String(payload.apIp || meta.ap_ip),
          String(payload.staIp || ''),
          nextCurrentIndex,
          nextLastScanned,
          nextBurstCount,
          nextBurstId
        );

      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }

    const updatedTasks = this.getTasks();
    const updateTasks = deviceWaveVersion !== serverWaveVersion;

    return {
      ok: true,
      serverEpochSec: Math.floor(nowMs / 1000),
      waveVersion: serverWaveVersion,
      ackedEvents: newEvents.length,
      insertedEvents: insertedTotal,
      updateTasks,
      tasksPipe: updateTasks ? tasksToPipePayload(updatedTasks) : '',
    };
  }

  getDashboardState({ heartbeatTimeoutMs = 8000, nowMs = Date.now() } = {}) {
    const meta = this.getMeta();
    const tasks = this.getTasks();
    const events = this.getEvents();

    const hasSeenDevice = meta.last_seen_ms > 0;
    const ageMs = hasSeenDevice ? Math.max(0, nowMs - meta.last_seen_ms) : null;
    const deviceConnected = hasSeenDevice && ageMs <= heartbeatTimeoutMs;

    const safeIndex =
      tasks.length > 0
        ? Math.min(Math.max(0, meta.current_index), tasks.length - 1)
        : 0;
    const currentTask = tasks.length > 0 ? tasks[safeIndex] : null;

    return {
      serverMode: 'cloud',
      deviceConnected,
      deviceLastSeenSecAgo: ageMs === null ? null : Math.floor(ageMs / 1000),
      waveVersion: meta.wave_version,
      currentTask,
      currentIndex: safeIndex,
      lastScanned: meta.last_scanned,
      unsyncedEvents: 0,
      syncedEventsCount: meta.last_burst_count,
      lastSyncBurstId: meta.last_burst_id,
      uptimeMs: meta.uptime_ms,
      apIp: meta.ap_ip,
      staIp: meta.sta_ip,
      tasks,
      events,
    };
  }

  close() {
    this.db.close();
  }
}
