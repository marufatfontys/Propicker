# PharmaPick — Wearable Pharmacy Order-Picking System

Full-stack **ProGlove-inspired wearable pharmacy order-picking system** built for offline-first warehouse operations across Wi-Fi dead zones, deployed on **Fontys EduCloud + Cloudflare Tunnel**.

## Workspace Layout

- [`/firmware`](firmware/) — PlatformIO C++ firmware for the **LilyGO T-Display-S3 Touch (`ESP32-S3R8`)** and **MH-ET LIVE Barcode Scanner V3.0 (GM65 engine)** implementing the full 5-screen touch workflow (`Login` → `ModeSelect` → `OrderQueue` → `BinGate` → `PickRun` → auto-return), on-device GS1 DataMatrix expiry/GTIN/serial verification, LittleFS offline caching, HTTPS dead-zone burst sync, and a built-in SoftAP setup portal (`http://192.168.4.1/`).
- [`/server`](server/) — **Node.js + Express + built-in SQLite (`node:sqlite`) + `bwip-js`** server persisting 12 pharmacy tables (`employees`, `locations`, `products`, `inventory`, `pick_bins`, `orders`, `order_items`, `pick_tasks`, `order_bins`, `picked_units`, `scan_events`, `device_meta`) at `server/data/pharmapick.db`. Serves the compiled Flutter Supervisor Panel (`/`), Client Order Portal (`/portal`), and Printable GS1/QR/Code 128 Labels (`/labels.html` & `/scan_sheet.html`).
- [`/supervisor_app`](supervisor_app/) — Dark Material 3 Flutter Web **Supervisor Monitoring Panel** (`#0F172A` / `#1E293B` / `#38BDF8`) featuring:
  - **Order Queue & Productivity** (priority-sorted `standard`/`d2p` → `Group5` → `Group4` → `herhaal`, Ambient/Cool filter, Products Picked Per Hour bar chart)
  - **Ongoing / Now Being Picked** (active pickers, assigned bins, interactive browser Pick Run simulator)
  - **Completed Picks & Recall Audit** (expandable GS1 serialized pack GTIN/batch/expiry/serial trail + Shift/Dead-Zone Scan Audit Log with CSV export)
  - **Stock & Bin Pool Tracking** (low-stock & expired alerts, `+25` restock, 20 packing bins with 2-hour cooldown & early release)
  - **Demo / Mock Mode** + live ESP32 wristband heartbeat & dead-zone indicator
- [`/docs`](docs/) — Fontys ICT LO2 documentation folder (`01_LO2_Analysis_PharmaPick_Maruf_Ahmed.docx`, `02_LO2_Advice_PharmaPick_Maruf_Ahmed.docx`, Markdown sources, and future Design/Realisation/Evaluation deliverables).

## End-to-End Architecture

```text
[Client Order Portal (/portal)] ──POST /api/orders (auto Ambient/Cold split)──▶ [Fontys EduCloud /server (:8000)]
                                                                                     ▲                    ▲
[ESP32-S3 Wristband] ──HTTPS /api/device/sync (LittleFS offline burst sync)──────────┘                    │
 • Login QR → Ambient/Cool → OrderQueue → BinGate → PickRun (Location + GS1)                             │
 • Built-in SoftAP setup portal at http://192.168.4.1/                                                    │
                                                                    [Supervisor Monitoring Panel (/)] ────┘
                                                                    [Printable GS1 Labels (/labels.html)]
```

## Quick Start

1. **Test locally with `/server`:**
   ```bash
   cd server
   npm install
   npm test
   npm start
   ```
   Open:
   - Supervisor Monitoring Panel: `http://localhost:8000/`
   - Client Order Portal: `http://localhost:8000/portal`
   - Printable GS1 DataMatrix / QR / Code 128 Labels: `http://localhost:8000/labels.html`

2. **Deploy to Fontys EduCloud with Cloudflare Tunnel (`--protocol http2`):**
   ```bash
   cd server
   bash deploy-educloud.sh
   bash show-url.sh
   ```

3. **Compile & flash ESP32-S3 (`/firmware`):**
   ```bash
   cd firmware
   pio run -t upload
   ```
   Join Wi-Fi **`ProGlove-Picker`** (`pick1234`) and open **`http://192.168.4.1/`** to enter your phone hotspot credentials + live Cloudflare Tunnel URL without reflashing.
