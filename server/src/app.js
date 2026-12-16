import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import express from 'express';

import { GROUP_CATEGORIES } from './seed_data.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const serverRoot = path.resolve(__dirname, '..');

export function createApp({
  db,
  webDir,
  deviceApiKey = '',
  heartbeatTimeoutMs = 8000,
}) {
  const app = express();

  app.use((req, res, next) => {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Accept, X-Device-Key');
    if (req.method === 'OPTIONS') return res.status(204).end();
    return next();
  });

  app.use(express.json({ limit: '512kb' }));
  app.use(express.text({ type: 'text/*', limit: '256kb' }));

  // Serve bundled bwip-js locally (100% offline GS1 DataMatrix, QR, Code 128 rendering)
  const bwipPath = path.join(serverRoot, 'node_modules', 'bwip-js', 'dist', 'bwip-js-min.js');
  app.get('/vendor/bwip-js-min.js', (_req, res) => {
    if (fs.existsSync(bwipPath)) {
      return res.sendFile(bwipPath);
    }
    return res.status(404).send('// bwip-js not installed');
  });

  // Health Check
  app.get('/api/health', (_req, res) => {
    const snap = db.getMonitorSnapshot({ heartbeatTimeoutMs });
    res.json({
      ok: true,
      mode: 'cloud',
      deviceConnected: snap.device.connected,
      deviceLastSeenSecAgo: snap.device.lastSeenSecAgo,
      openOrders: snap.kpis.openOrders,
      ongoingOrders: snap.kpis.ongoingOrders,
      completedOrders: snap.kpis.completedOrders,
      eventCount: snap.events.length,
    });
  });

  // Full Supervisor Monitoring Snapshot (also aliased at /api/state)
  const handleMonitor = (req, res) => {
    const mode = req.query.mode === 'ambient' || req.query.mode === 'cool' ? req.query.mode : null;
    res.json(db.getMonitorSnapshot({ mode, heartbeatTimeoutMs }));
  };
  app.get('/api/monitor', handleMonitor);
  app.get('/api/state', handleMonitor);

  // Client-Side Order Portal APIs
  app.get('/api/products', (_req, res) => {
    res.json({
      products: db.getProducts(),
      groupCategories: GROUP_CATEGORIES,
    });
  });

  app.post('/api/orders', (req, res) => {
    const { items, groupName, category } = req.body || {};
    const result = db.placeOrder({ items, groupName, category });
    res.status(result.ok ? 200 : 400).json(result);
  });

  // Browser PickRun & Supervisor Controls
  app.get('/api/orders/:id/pick-run', (req, res) => {
    const id = Number.parseInt(req.params.id, 10);
    const mode = req.query.mode === 'ambient' || req.query.mode === 'cool' ? req.query.mode : null;
    res.json(db.getPickRun(id, mode));
  });

  app.post('/api/orders/:id/assign-bin', (req, res) => {
    const id = Number.parseInt(req.params.id, 10);
    const { binCode, picker } = req.body || {};
    const result = db.assignBin({ orderId: id, binCode, picker: picker || 'Supervisor Web' });
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/orders/:id/add-bin', (req, res) => {
    const id = Number.parseInt(req.params.id, 10);
    const { binCode } = req.body || {};
    const result = db.addOrderBin({ orderId: id, binCode });
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/orders/:id/stop', (req, res) => {
    const id = Number.parseInt(req.params.id, 10);
    const result = db.stopPicking({ orderId: id });
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/tasks/:taskId/confirm-pick', (req, res) => {
    const taskId = Number.parseInt(req.params.taskId, 10);
    const { scannedLocation, scannedSku, gtin, batch, expiry, serial, picker } = req.body || {};
    const result = db.confirmPick({
      taskId,
      scannedLocation,
      scannedSku,
      gtin,
      batch,
      expiry,
      serial,
      picker: picker || 'Supervisor Web',
    });
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/tasks/:taskId/skip', (req, res) => {
    const taskId = Number.parseInt(req.params.taskId, 10);
    const { picker } = req.body || {};
    const result = db.skipTask({ taskId, picker: picker || 'Supervisor Web' });
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/inventory/:productId/restock', (req, res) => {
    const productId = Number.parseInt(req.params.productId, 10);
    const delta = req.body?.delta ?? 25;
    const result = db.restockProduct(productId, delta);
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/bins/:qrCode/release', (req, res) => {
    const result = db.releaseBin(req.params.qrCode);
    res.status(result.ok ? 200 : 400).json(result);
  });

  app.post('/api/clear_logs', (_req, res) => {
    db.clearLogs();
    res.json({ ok: true });
  });

  // Printable Labels & Badges Data
  app.get('/api/labels', (_req, res) => {
    res.json({
      employees: db.getEmployees(),
      products: db.getProducts(),
      bins: db.getPackingBinsStatus(),
      locations: db.getLocations(),
    });
  });

  // ESP32-S3 Wristband Bi-Directional HTTPS Sync Endpoint
  app.post('/api/device/sync', (req, res) => {
    if (deviceApiKey) {
      const provided = req.get('X-Device-Key') || '';
      if (provided !== deviceApiKey) {
        return res.status(401).json({ ok: false, error: 'Invalid X-Device-Key' });
      }
    }
    const payload = req.body && typeof req.body === 'object' ? req.body : {};
    return res.json(db.handleDeviceSync(payload));
  });

  // Static Pages: Separate Client Order Portal (/portal), Labels (/labels), & Supervisor App (/)
  if (webDir && fs.existsSync(webDir)) {
    const sendWebFile = (filename) => (_req, res, next) => {
      const target = path.join(webDir, filename);
      if (fs.existsSync(target)) return res.sendFile(target);
      return next();
    };

    app.get('/portal', sendWebFile('portal.html'));
    app.get('/portal/', sendWebFile('portal.html'));
    app.get('/order-portal', sendWebFile('portal.html'));
    app.get('/labels', sendWebFile('labels.html'));
    app.get('/labels/', sendWebFile('labels.html'));
    app.get('/scan_sheet.html', sendWebFile('labels.html'));

    app.use(express.static(webDir));
    app.get('*', (req, res, next) => {
      if (req.path.startsWith('/api/')) return next();
      const indexFile = path.join(webDir, 'index.html');
      if (fs.existsSync(indexFile)) return res.sendFile(indexFile);
      return next();
    });
  }

  return app;
}
