import assert from 'node:assert/strict';
import test from 'node:test';

import { createApp } from '../src/app.js';
import { PickerDatabase } from '../src/db.js';

async function startTestServer(options = {}) {
  const db = new PickerDatabase(':memory:');
  const app = createApp({
    db,
    webDir: null,
    deviceApiKey: options.deviceApiKey || '',
    heartbeatTimeoutMs: options.heartbeatTimeoutMs ?? 5000,
  });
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

test('seeds default wave, syncs dead-zone burst with deduplication, and detects waveVersion updates', async () => {
  const srv = await startTestServer({ deviceApiKey: 'secret-123' });
  try {
    // 1. Initial state before wristband connects -> deviceConnected is false
    const res1 = await fetch(`${srv.baseUrl}/api/state`);
    assert.equal(res1.status, 200);
    const s1 = await res1.json();
    assert.equal(s1.serverMode, 'cloud');
    assert.equal(s1.deviceConnected, false);
    assert.equal(s1.tasks.length, 4);
    assert.equal(s1.waveVersion, 1);

    // 2. Rejects unauthorized device sync when DEVICE_API_KEY is set
    const unauth = await fetch(`${srv.baseUrl}/api/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ bootId: 'boot-A', waveVersion: 1 }),
    });
    assert.equal(unauth.status, 401);

    // 3. Wristband reconnects after dead zone with 2 offline events + progress
    const syncPayload = {
      bootId: 'boot-A',
      waveVersion: 1,
      currentIndex: 1,
      lastScanned: 'SKU-1001',
      uptimeMs: 32000,
      apIp: '192.168.4.1',
      staIp: '172.20.10.4',
      tasks: [
        { id: 'T-101', qtyPicked: 2, status: 'DONE' },
      ],
      newEvents: [
        { seq: 1, type: 'PICKED', taskId: 'T-101', bin: 'A-01-04', item: 'M8 Hex Bolt Pack', barcode: 'SKU-1001', detail: 'Qty 1/2', epochSec: 1765890001, uptimeMs: 12000, offline: true },
        { seq: 2, type: 'PICKED', taskId: 'T-101', bin: 'A-01-04', item: 'M8 Hex Bolt Pack', barcode: 'SKU-1001', detail: 'Qty 2/2 (Task DONE)', epochSec: 1765890005, uptimeMs: 16000, offline: true },
      ],
    };

    const syncRes = await fetch(`${srv.baseUrl}/api/device/sync`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Device-Key': 'secret-123',
      },
      body: JSON.stringify(syncPayload),
    });
    assert.equal(syncRes.status, 200);
    const syncData = await syncRes.json();
    assert.equal(syncData.ok, true);
    assert.equal(syncData.updateTasks, false);
    assert.equal(syncData.insertedEvents, 2);

    // 4. Retrying the exact same burst does NOT duplicate events
    const retryRes = await fetch(`${srv.baseUrl}/api/device/sync`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Device-Key': 'secret-123',
      },
      body: JSON.stringify(syncPayload),
    });
    const retryData = await retryRes.json();
    assert.equal(retryData.insertedEvents, 0);

    // 5. Supervisor polls /api/state -> sees deviceConnected=true, DONE task, 2 events
    const s2 = await (await fetch(`${srv.baseUrl}/api/state`)).json();
    assert.equal(s2.deviceConnected, true);
    assert.equal(s2.tasks[0].status, 'DONE');
    assert.equal(s2.tasks[0].qtyPicked, 2);
    assert.equal(s2.events.length, 2);
    assert.equal(s2.syncedEventsCount, 2);
    assert.equal(s2.lastSyncBurstId, 1);

    // 6. Supervisor pushes new pipe-delimited wave -> waveVersion bumps to 2
    const pushRes = await fetch(`${srv.baseUrl}/api/tasks`, {
      method: 'POST',
      headers: { 'Content-Type': 'text/plain' },
      body: 'T-201|Z-09-01|Laser Sensor|SKU-7777|1|0|PENDING',
    });
    const pushData = await pushRes.json();
    assert.equal(pushData.ok, true);
    assert.equal(pushData.waveVersion, 2);

    // 7. Next wristband sync with old waveVersion=1 receives updateTasks=true + tasksPipe
    const syncRes2 = await fetch(`${srv.baseUrl}/api/device/sync`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Device-Key': 'secret-123',
      },
      body: JSON.stringify({ bootId: 'boot-A', waveVersion: 1, newEvents: [] }),
    });
    const syncData2 = await syncRes2.json();
    assert.equal(syncData2.updateTasks, true);
    assert.equal(syncData2.waveVersion, 2);
    assert.equal(syncData2.tasksPipe, 'T-201|Z-09-01|Laser Sensor|SKU-7777|1|0|PENDING');
  } finally {
    await srv.close();
  }
});
