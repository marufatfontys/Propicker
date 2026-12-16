# Wearable Warehouse Scanner Firmware (`/firmware`)

PlatformIO C++ firmware for the **LilyGO T-Display-S3 Touch (`ESP32-S3R8`)** paired with an **MH-ET LIVE Barcode Scanner V3.0 (GM65 engine)**.

## Wiring Reference

| Subsystem | LilyGO T-Display-S3 Pin | Signal / Notes |
| --- | --- | --- |
| Power Latch | `GPIO 15` (`PIN_POWER_ON`) | Driven `HIGH` at boot for power-bank / battery operation |
| LCD Backlight | `GPIO 38` (`PIN_LCD_BL`) | PWM dimming via ESP32 Core 3.x `ledcAttach` / `ledcWrite` |
| Backup Scan Button | `GPIO 14` (`BTN_RIGHT`) | Active-LOW physical backup trigger (`~T.`) |
| LCD 8-bit Parallel | `DC=7, CS=6, WR=8, RD=9, RST=5`, `D0..D7=39,40,41,42,45,46,47,48` | ST7789 170x320, offsets `(35,0,35,0)`, landscape (`rotation=1`) |
| CST816 Touch (`0x15`) | `SDA=18, SCL=17, INT=16, RST=21` | Landscape-mapped single-tap input + wake-on-first-tap safety |
| GM65 Scanner UART1 | `RX=44` -> Scanner `S-TX`, `TX=43` -> Scanner `S-RX` | `9600 8N1` continuous listening + `~T.` backup trigger |

## MH-ET LIVE V3.0 (GM65) One-Time Scanner Setup

Scan the configuration barcodes in the MH-ET LIVE V3.0 / GM65 manual once:
1. **UART Output Mode** (9600 bps, 8N1)
2. **Auto-Sensing / Induction Mode** (primary hands-free scanning when a QR/barcode enters focus)
3. **CR/LF Suffix** (optional — firmware also completes scans via a 60 ms inter-character idle timeout)

Both `BTN_RIGHT` (GPIO 14) and the touchscreen `SCAN` button send `~T.` over UART1 as a backup manual trigger. A 2-second duplicate-barcode cooldown prevents accidental double reads in Auto-Sensing mode.

## Build & Flash (PlatformIO)

```bash
cd firmware
pio run
pio run -t upload
pio device monitor -b 115200
```

## REST API (SoftAP `ProGlove-Picker` / `pick1234` @ `192.168.4.1`)

- `GET /api/state` (optional `?ts=<unix_epoch_sec>` for automatic clock calibration) — returns `{ currentTask, lastScanned, tasks, events, ... }` and resets persisted `unsyncedEvents` to `0`.
- `POST /api/tasks` — replaces `/tasks.txt` in `LittleFS` from pipe-delimited lines (`id|bin|item|barcode|qtyReq|qtyPicked|status`).
- `POST /api/reset` — resets all tasks to `qtyPicked=0` and `status="PENDING"`.
- `POST /api/clear_logs` — deletes `/events.jsonl` and resets `unsyncedEvents`.
