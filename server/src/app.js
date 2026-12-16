import fs from 'node:fs';
import path from 'node:path';
import express from 'express';

import { parsePipeTasks } from './db.js';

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
    if (req.method === 'OPTIONS') {
      return res.status(204).end();
    }
    return next();
  });

  app.use(express.json({ limit: '512kb' }));
  app.use(express.text({ type: 'text/*', limit: '256kb' }));

  // Health endpoint for EduCloud / Cloudflare / Docker checks
  app.get('/api/health', (_req, res) => {
    const state = db.getDashboardState({ heartbeatTimeoutMs });
    res.json({
      ok: true,
      mode: 'cloud',
      deviceConnected: state.deviceConnected,
      deviceLastSeenSecAgo: state.deviceLastSeenSecAgo,
      waveVersion: state.waveVersion,
      taskCount: state.tasks.length,
      eventCount: state.events.length,
    });
  });

  // Supervisor Dashboard state polling endpoint (compatible with ESP32 /api/state)
  app.get('/api/state', (_req, res) => {
    const state = db.getDashboardState({ heartbeatTimeoutMs });
    res.json(state);
  });

  // Supervisor Dashboard pushes updated wave (accepts pipe-delimited text OR JSON array)
  app.post('/api/tasks', (req, res) => {
    let tasks = [];
    if (typeof req.body === 'string') {
      tasks = parsePipeTasks(req.body);
    } else if (req.body && Array.isArray(req.body.tasks)) {
      tasks = req.body.tasks;
    } else if (Array.isArray(req.body)) {
      tasks = req.body;
    }

    const waveVersion = db.replaceTasks(tasks);
    res.json({ ok: true, count: tasks.length, waveVersion });
  });

  app.post('/api/reset', (_req, res) => {
    const waveVersion = db.resetWave();
    res.json({ ok: true, waveVersion });
  });

  app.post('/api/clear_logs', (_req, res) => {
    db.clearLogs();
    res.json({ ok: true });
  });

  // ESP32-S3 Wristband HTTPS Sync Endpoint (bi-directional wave + offline burst upload)
  app.post('/api/device/sync', (req, res) => {
    if (deviceApiKey) {
      const provided = req.get('X-Device-Key') || '';
      if (provided !== deviceApiKey) {
        return res.status(401).json({ ok: false, error: 'Invalid X-Device-Key' });
      }
    }

    const payload = req.body && typeof req.body === 'object' ? req.body : {};
    const result = db.handleDeviceSync(payload);
    return res.json(result);
  });

  // Serve Flutter Web Dashboard & /scan_sheet.html from same HTTPS origin
  if (webDir && fs.existsSync(webDir)) {
    app.use(express.static(webDir));
    app.get('*', (req, res, next) => {
      if (req.path.startsWith('/api/')) return next();
      const indexFile = path.join(webDir, 'index.html');
      if (fs.existsSync(indexFile)) {
        return res.sendFile(indexFile);
      }
      return next();
    });
  }

  return app;
}
