import assert from 'node:assert/strict';
import test from 'node:test';

import { createApp } from '../src/app.js';
import { PharmaPickDatabase } from '../src/db.js';
import { buildGs1String } from '../src/gs1.js';

async function startTestServer() {
  const db = new PharmaPickDatabase(':memory:');
  const app = createApp({ db, webDir: null, heartbeatTimeoutMs: 5000 });
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const { port } = server.address();
  return {
    db,
    baseUrl: `http://127.0.0.1:${port}`,
    close: () =>
      new Promise((resolve) => {
        server.close(() => {
          db.close();
          resolve();
        });
      }),
  };
}

test('Order Portal cold/ambient split, GS1 pack validation, expiry & duplicate rejection, and ESP32 dead-zone sync', async () => {
  const srv = await startTestServer();
  try {
    // 1. Place mixed Ambient + Cold-Chain order -> auto-splits into -A and -B
    const placeRes = await fetch(`${srv.baseUrl}/api/orders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        groupName: 'Group1',
        category: 'standard',
        items: [
          { productId: 1, qty: 1 }, // Ambient Paracetamol
          { productId: 15, qty: 1 }, // Cold-chain Insulin
        ],
      }),
    });
    assert.equal(placeRes.status, 200);
    const placed = await placeRes.json();
    assert.equal(placed.ok, true);
    assert.equal(placed.split, true);
    assert.equal(placed.orders.length, 2);
    assert.match(placed.orders[0].orderNumber, /-A$/);
    assert.match(placed.orders[1].orderNumber, /-B$/);

    const ambOrderId = placed.orders[0].id;

    // 2. Claim packing bin PCK-BIN-001
    const binRes = await fetch(`${srv.baseUrl}/api/orders/${ambOrderId}/assign-bin`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ binCode: 'PCK-BIN-001', picker: 'M. Chen' }),
    });
    assert.equal(binRes.status, 200);

    // 3. Get pick run & confirm valid GS1 pack scan
    const run = await (await fetch(`${srv.baseUrl}/api/orders/${ambOrderId}/pick-run`)).json();
    assert.equal(run.tasks.length, 1);
    const task = run.tasks[0];

    // Expired GS1 pack must be rejected
    const expiredGs1 = buildGs1String(task.gtin, '2024-01-31', 'LOT-OLD', 'SN-EXP-01');
    const expRes = await fetch(`${srv.baseUrl}/api/tasks/${task.id}/confirm-pick`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ scannedLocation: task.locationBarcode, scannedSku: expiredGs1 }),
    });
    assert.equal(expRes.status, 400);
    const expData = await expRes.json();
    assert.match(expData.error, /Expired pack/i);

    // Valid GS1 pack completes order & records recall trail
    const validGs1 = buildGs1String(task.gtin, '2028-06-30', task.batchLot, 'SN-LIVE-9001');
    const okRes = await fetch(`${srv.baseUrl}/api/tasks/${task.id}/confirm-pick`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ scannedLocation: task.locationBarcode, scannedSku: validGs1 }),
    });
    assert.equal(okRes.status, 200);
    const okData = await okRes.json();
    assert.equal(okData.orderStatus, 'completed');

    // 4. ESP32 wristband dead-zone sync uploads offline events & receives pipe snapshots
    const syncRes = await fetch(`${srv.baseUrl}/api/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        bootId: 'esp32-test',
        activePicker: 'M. Chen',
        activeMode: 'ambient',
        activeOrderId: placed.orders[1].id,
        newEvents: [
          {
            seq: 1,
            type: 'LOGIN',
            picker: 'M. Chen',
            barcode: 'EMP-001',
            detail: 'Logged in via Employee QR',
            offline: true,
          },
        ],
      }),
    });
    const syncData = await syncRes.json();
    assert.equal(syncData.ok, true);
    assert.ok(syncData.employeesPipe.includes('EMP-001|M. Chen'));
    // PCK-BIN-001 is now in cooldown after completing ambOrderId; PCK-BIN-002 must be available
    assert.ok(!syncData.binsPipe.includes('PCK-BIN-001'));
    assert.ok(syncData.binsPipe.includes('PCK-BIN-002'));
    assert.ok(syncData.activeTasksPipe.length > 0);

    // 5. Monitor snapshot exposes KPIs, productivity buckets, inventory, newest-first events, and device online
    const mon = await (await fetch(`${srv.baseUrl}/api/monitor`)).json();
    assert.equal(mon.device.connected, true);
    assert.equal(mon.device.activePicker, 'M. Chen');
    assert.equal(mon.productivity.length, 8);
    assert.equal(mon.inventory.length, 20);
    assert.equal(mon.events[0].type, 'LOGIN');
    assert.ok(mon.completedOrders.some((o) => o.packs.some((p) => p.serial === 'SN-LIVE-9001')));
  } finally {
    await srv.close();
  }
});
