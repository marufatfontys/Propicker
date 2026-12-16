# Fontys EduCloud Server (`/server`)

Lightweight **Node.js + Express + built-in SQLite (`node:sqlite`)** server designed to run behind a **Named Cloudflare Tunnel** on your Fontys EduCloud VM.

It serves **everything on a single port (`8000`)**:
- `/` — Flutter Supervisor Dashboard (`supervisor_app/build/web`)
- `/scan_sheet.html` — Printable & screen-scannable QR / Code-128B warehouse bin labels
- `/api/state`, `/api/tasks`, `/api/reset`, `/api/clear_logs` — Supervisor Dashboard API (same-origin HTTPS, zero CORS/mixed-content issues)
- `/api/device/sync` — Bi-directional HTTPS sync endpoint for the ESP32-S3 wristband (idempotent offline burst uploads + `waveVersion` task updates)

---

## Option 1: Deploy on Fontys EduCloud with Docker Compose + Named Cloudflare Tunnel (Recommended)

### 1. Create a Named Tunnel in Cloudflare Zero Trust
1. Open [Cloudflare Zero Trust](https://one.dash.cloudflare.com/) -> **Networks** -> **Tunnels** -> **Create a tunnel** -> choose **Cloudflared**.
2. Name it (e.g. `proglove-picker`) and copy the **Tunnel Token** (`eyJ...`).
3. Under **Public Hostname**, add your fixed domain (e.g. `picker.yourdomain.com`):
   - **Service Type:** `HTTP`
   - **URL:** `picker-server:8000` *(if using Docker Compose)* or `localhost:8000` *(if running bare-metal Node.js)*.

### 2. Copy the repo to your Fontys EduCloud VM & launch
```bash
cd server
cp .env.example .env
# Edit .env and paste your CLOUDFLARE_TUNNEL_TOKEN (and optional DEVICE_API_KEY)
nano .env

docker compose up -d --build
```
Verify it's live:
```bash
docker compose logs -f picker-server
```
Then open `https://picker.yourdomain.com` in any browser (and `https://picker.yourdomain.com/scan_sheet.html` for the QR/barcode sheet).

---

## Option 2: Bare-Metal Node.js (22+) + `cloudflared` on EduCloud

```bash
cd server
npm install --omit=dev
PORT=8000 DEVICE_API_KEY="" npm start
```
In a second service/terminal (with Public Hostname pointing to `http://localhost:8000`):
```bash
cloudflared tunnel run --token <YOUR_CLOUDFLARE_TUNNEL_TOKEN>
```

---

## Connecting the ESP32-S3 Wristband (No Reflashing Needed!)
1. Power on the LilyGO T-Display-S3 Touch.
2. Join its built-in SoftAP Wi-Fi: **`ProGlove-Picker`** (password **`pick1234`**) from your phone or laptop.
3. Open **`http://192.168.4.1/`** in your browser.
4. Enter:
   - Your **Phone Hotspot / Wi-Fi SSID & Password**
   - Your **Named Cloudflare Tunnel URL** (e.g. `https://picker.yourdomain.com`)
   - Optional **Device API Key** (must match `DEVICE_API_KEY` in `server/.env`)
5. Click **Save & Reconnect**. The wristband stores this in LittleFS (`/cloud.json`), connects to your hotspot, and begins syncing over HTTPS automatically.

**Dead-Zone Demo:** Turn off your phone hotspot (or walk out of range) -> the wristband header flips to **`OFFLINE(N)`** and caches every scan in `LittleFS`, while the EduCloud dashboard flips to **`DEAD ZONE — CACHING LOCALLY`**. Turn Wi-Fi back on -> all cached scans burst-sync to SQLite and appear in the live Audit Log with `CACHED IN DEAD ZONE` badges!
