# PharmaPick Wristband Firmware (`/firmware`)

PlatformIO C++ firmware for the **LilyGO T-Display-S3 Touch (`ESP32-S3R8`)** paired with an **MH-ET LIVE Barcode Scanner V3.0 (GM65 engine)**.

## Wiring Reference

| Subsystem | LilyGO T-Display-S3 Pin | Signal / Notes |
| --- | --- | --- |
| Power Latch | `GPIO 15` (`PIN_POWER_ON`) | Driven `HIGH` at boot for power-bank / battery operation |
| LCD Backlight | `GPIO 38` (`PIN_LCD_BL`) | PWM dimming via ESP32 Core 3.x `ledcAttach` / `ledcWrite` |
| Backup Scan Button | `GPIO 14` (`BTN_RIGHT`) | Active-LOW physical backup trigger (`~T.`) |
| LCD 8-bit Parallel | `DC=7, CS=6, WR=8, RD=9, RST=5`, `D0..D7=39,40,41,42,45,46,47,48` | ST7789 170x320, offsets `(35,0,35,0)`, landscape (`rotation=1`) |
| CST816 Touch (`0x15`) | `SDA=18, SCL=17, INT=16, RST=21` | Landscape-mapped single-tap input + wake-on-first-tap safety |
| GM65 Scanner UART1 | `RX=44` -> Scanner `S-TX`, `TX=43` -> Scanner `S-RX` | `9600 8N1` continuous listening (preserves `0x1D` FNC1 for GS1) + `~T.` backup trigger |

## 5-Screen Wristband Picking Workflow

1. **Login** — Scan Employee QR badge (`EMP-001`..`EMP-003`).
2. **Mode Select** — Tap `AMBIENT` (Zone `1.x`) or `COOL` (Zone `2.x`).
3. **Order Queue** — Priority-sorted paginated queue for the selected storage zone; tap any order to open.
4. **Bin Gate** — Scan Packing Bin QR (`PCK-BIN-001`..`020`) to claim/resume the order.
5. **Pick Run** — 2-step verification per line in numeric walk order:
   - Step 1: Scan Shelf Location Code 128 (`1.1.1.1`)
   - Step 2: Scan Medicine Pack (plain SKU or **GS1 DataMatrix** with on-device GTIN, expiry date, and duplicate-serial verification)
   - Two-tap `EMPTY` confirmation, `STOP` to pause, and **automatic return to `OrderQueue`** when the final line completes.

All active state and offline events persist in LittleFS (`/employees.txt`, `/bins.txt`, `/orders.txt`, `/tasks.txt`, `/events.jsonl`, `/cloud_queue.jsonl`, `/meta.txt`, `/cloud.cfg`) and burst-sync to `/api/device/sync` when Wi-Fi returns.

## MH-ET LIVE V3.0 (GM65) One-Time Scanner Setup

Scan the configuration barcodes in the MH-ET LIVE V3.0 / GM65 manual once:
1. **UART Output Mode** (9600 bps, 8N1)
2. **Auto-Sensing / Induction Mode** (primary hands-free scanning when a QR/DataMatrix/barcode enters focus)
3. **CR/LF Suffix** (optional — firmware also completes scans via a 60 ms inter-character idle timeout while preserving `0x1D` FNC1 bytes)

Both `BTN_RIGHT` (GPIO 14) and the touchscreen `SCAN` button send `~T.` over UART1 as a backup manual trigger. A 2-second duplicate-barcode cooldown prevents accidental double reads.

## Build & Flash (PlatformIO)

```bash
cd firmware
pio run
pio run -t upload
pio device monitor -b 115200
```

## Built-In SoftAP Setup Portal (`ProGlove-Picker` / `pick1234` @ `http://192.168.4.1/`)

Connect to Wi-Fi **`ProGlove-Picker`** (`pick1234`) and open **`http://192.168.4.1/`** to configure your phone hotspot SSID/password and the live EduCloud Cloudflare Tunnel URL (persisted in `/cloud.cfg` on LittleFS).
