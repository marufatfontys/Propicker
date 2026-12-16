# Wearable Warehouse Order-Picking Scanner Prototype

Full-stack prototype inspired by **ProGlove MAI**, built for offline-first warehouse order picking across Wi-Fi dead zones, ready for **Fontys EduCloud + Cloudflare Tunnel** deployment.

## Workspace Layout

- [`/firmware`](firmware/) — PlatformIO C++ firmware for the **LilyGO T-Display-S3 Touch (`ESP32-S3R8`)** and **MH-ET LIVE Barcode Scanner V3.0 (GM65 engine)** with LittleFS offline queuing, HTTPS cloud sync, and a built-in SoftAP setup portal (`http://192.168.4.1/`).
- [`/server`](server/) — Lightweight **Node.js + Express + built-in SQLite (`node:sqlite`)** EduCloud server + `Dockerfile` + `docker-compose.yml` (with Named Cloudflare Tunnel `cloudflared` sidecar).
- [`/supervisor_app`](supervisor_app/) — Dark Material 3 Flutter web supervisor dashboard (`picker_supervisor`).
- [`demo_scan_sheet.html`](demo_scan_sheet.html) — 100% offline printable & screen-scannable QR + Code 128B bin labels (also served at `/scan_sheet.html`).

## End-to-End Architecture

```text
[ESP32-S3 Wristband] ──HTTPS sync (Hotspot/Wi-Fi)──▶ [Fontys EduCloud /server (:8000)] ◀──HTTPS (Cloudflare Tunnel)── [Supervisor Web App]
 • LittleFS offline cache (/tasks.txt, /cloud_queue)   • Serves Flutter build/web + /scan_sheet.html                     • Auto same-origin API
 • SoftAP setup portal at http://192.168.4.1/          • SQLite persistence + idempotent dead-zone sync                  • Demo / Mock Mode
 • Auto-Sensing GM65 + ~T. backup triggers             • Tracks ESP32 heartbeat (DEAD ZONE after >8s)                    • CSV Export & Wave Editor
```

## Quick Start

1. **Test locally with `/server`:**
   ```bash
   cd server
   npm install
   npm test
   npm start
   ```
   Open `http://localhost:8000` (and `http://localhost:8000/scan_sheet.html`).
2. **Deploy to Fontys EduCloud with Named Cloudflare Tunnel:**
   See [`server/README.md`](server/README.md).
3. **Compile & flash ESP32-S3:**
   ```bash
   cd firmware
   pio run -t upload
   ```
   Join Wi-Fi **`ProGlove-Picker`** (`pick1234`) and open **`http://192.168.4.1/`** to enter your phone hotspot + Cloudflare Tunnel URL without reflashing.
