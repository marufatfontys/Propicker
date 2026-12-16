import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { createApp } from './app.js';
import { PickerDatabase } from './db.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const serverRoot = path.resolve(__dirname, '..');

const port = Number.parseInt(process.env.PORT || '8000', 10);
const host = process.env.HOST || '0.0.0.0';
const dbPath = process.env.DB_PATH || path.join(serverRoot, 'data', 'picker.db');
const bundledPublicDir = path.join(serverRoot, 'public');
const flutterBuildDir = path.resolve(serverRoot, '..', 'supervisor_app', 'build', 'web');
const webDir =
  process.env.WEB_DIR ||
  (fs.existsSync(bundledPublicDir) ? bundledPublicDir : flutterBuildDir);
const deviceApiKey = (process.env.DEVICE_API_KEY || '').trim();
const heartbeatTimeoutMs = Number.parseInt(process.env.HEARTBEAT_TIMEOUT_MS || '8000', 10);

const db = new PickerDatabase(dbPath);
const app = createApp({ db, webDir, deviceApiKey, heartbeatTimeoutMs });

const server = app.listen(port, host, () => {
  console.log(`[Picker Cloud Server] Listening on http://${host}:${port}`);
  console.log(`[Picker Cloud Server] SQLite DB: ${dbPath}`);
  console.log(`[Picker Cloud Server] Web UI Dir: ${webDir}`);
  console.log(
    `[Picker Cloud Server] Device API Key: ${deviceApiKey ? 'ENABLED' : 'disabled (open lab mode)'}`
  );
});

for (const sig of ['SIGINT', 'SIGTERM']) {
  process.on(sig, () => {
    console.log(`[Picker Cloud Server] Shutting down (${sig})...`);
    server.close(() => {
      db.close();
      process.exit(0);
    });
  });
}
