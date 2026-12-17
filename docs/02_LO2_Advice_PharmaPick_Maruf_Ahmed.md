# LO2 — Advice: Technical Research, Comparisons & Recommended Approach

**Comparing Candidate Wearable Hardware, Barcode Standards, Offline Sync Protocols, Frontend Stacks, Backend Hosting Models & Embedded Rendering Engines Before Starting Implementation**

| Field | Details |
| :--- | :--- |
| **Student** | Maruf Ahmed |
| **Assigned Role** | Software Engineering (SE) — Individual Semester Final Project |
| **Project Title** | **PharmaPick** — Offline-First Wearable Pharmacy Order-Picking & GS1 Traceability System |
| **Project Stage** | Pre-Development Technical Research (Before Architecture & Coding) |
| **LO2 Phase** | 2. Advice *(What Options Exist, Trade-Offs & Which Approach Should We Choose?)* |
| **Inputs From** | `01_LO2_Analysis_PharmaPick_Maruf_Ahmed.md` (`FR-01`–`FR-12`, `NFR-01`–`NFR-08`, MoSCoW) |
| **Next Phase** | 3. Design *(Hardware Pinout, 12-Table SQLite Schema, REST Contracts & UI Flows)* |

---

> **Chronological Context & Evaluation Criteria (Pre-Development Phase)**
>
> **When This Document Takes Place:** This Advice document builds directly on the validated problem statement, regulatory findings, and requirements from Phase 1 (Analysis). Before committing to production code, I objectively compared realistic engineering alternatives across six foundational technical decisions against our non-negotiable constraints: **€0 cloud hosting budget**, **≤ €45 wearable hardware BOM**, **100% offline dead-zone operation inside steel aisles and `2 °C – 8 °C` cold rooms**, **EU FMD (`2016/161`) GS1 DataMatrix compliance**, **60 FPS flicker-free wrist legibility**, and **zero-install browser demos for evaluators**.

---

## 1. Describe — Key Technical Questions to Advise Before Coding

Phase 1 (Analysis) uncovered tight operational constraints that rule out many conventional "tutorial" tech stacks. Before writing firmware or backend code, I researched and compared concrete alternatives for six architectural decisions:

1. **Decision 1 (Wearable Hardware & Scanner Form Factor):** Should we build a custom ESP32-S3 + 2D UART wearable wristband (`LilyGO T-Display-S3 Touch` + `GM65`), purchase commercial industrial wearables (`ProGlove MARK Display` / `Zebra RS5100`), or use a consumer smartphone camera app?
2. **Decision 2 (Barcode & Serialization Standard):** Should we enforce **GS1 DataMatrix** (`(01)(17)(10)(21)`) with plain SKU fallback, rely on plain **1D Code 128 / EAN-13** SKUs only, or adopt **UHF RFID** tags?
3. **Decision 3 (Offline Dead-Zone Storage & Sync Protocol):** Should the wristband sync via **LittleFS Flash Queue + Stateless Idempotent HTTPS Polling on Core 0**, **Persistent WebSockets / MQTT**, or **Cloud-Only Online REST Requests**?
4. **Decision 4 (Supervisor Panel, Client Portal & Label Generation Stack):** Should we build the monitoring dashboard in **Flutter Web** + standalone HTML `/portal` & offline `bwip-js` `/labels.html`, keep a low-code **Retool** app, or build a **React / Next.js** SPA?
5. **Decision 5 (Backend, Database & Hosting Strategy):** Should we deploy **Node.js + Express + Built-in SQLite (`node:sqlite`)** on a **Fontys EduCloud Ubuntu VM + Cloudflare Tunnel (`--protocol http2`)**, use **Serverless PaaS (`Vercel + Turso`)**, **Render/Railway Free Tier**, or **Firebase / Supabase**?
6. **Decision 6 (On-Device Embedded UI Rendering Engine):** Should we render the 320×170 touchscreen using **Double-Buffered `Arduino_GFX` (`Arduino_Canvas` in PSRAM) + `U8g2` Proportional Fonts**, **LVGL**, or **Direct Unbuffered LCD Drawing**?

---

## 2. Decision 1 — Wearable Hardware & Scanner Form Factor

| Evaluation Criterion | Option A: Custom ESP32-S3 Touch + GM65 UART Scanner *(Recommended)* | Option B: ProGlove MARK Display (Commercial Industrial) | Option C: Zebra RS5100 Ring Scanner | Option D: Consumer Smartphone Camera App |
| :--- | :--- | :--- | :--- | :--- |
| **Hardware Cost (per Picker)** | **~€25–€35 BOM** (`LilyGO T-Display-S3 Touch` ~$13–$20 + `GM65/MH-ET LIVE V3.0` ~$6–$12) [1][2] | **€1,000–€1,450+** per unit + recurring *INSIGHT* platform licensing [3] | **€750–€950** per unit + requires a separate paired mobile computer [3] | €200–€600/phone, requires rugged wrist mount |
| **Hands-Free Ergonomics** | Back-of-wrist form factor; **Auto-Sensing induction** reads automatically without holding a gun; keeps both hands free | Industry benchmark (~48g, 4–6s saved/scan, up to 33% fewer errors) [3] | Finger-ring form (~70g), high-speed SE4710/SE4720 engine, no wrist screen [3] | Poor ergonomics — bulky on wrist, autofocus lag in dim aisles/cold rooms |
| **GS1 DataMatrix & `0x1D` Support** | Dedicated `648×488` CMOS engine decodes 1D Code 128, QR, and **2D GS1 DataMatrix** (preserving raw `0x1D` FNC1 over UART) in low light (`6500K` LED) [2] | Native 1D/2D industrial scan engine + E-Ink display | Native omnidirectional 1D/2D scan engine | Software camera decoding struggles with glossy curved medicine boxes & cold-room condensation |
| **Programmability & Offline Control** | Full C++ control over `16 MB` Flash (`LittleFS`), `8 MB` OPI PSRAM, dual-core 240 MHz CPU, custom 5-screen UI, and SoftAP provisioning [1] | Closed proprietary SDK; depends on ProGlove Gateway/Android host | Bluetooth HID/SSI peripheral only — cannot run standalone offline logic | Full programmability, but battery drains rapidly with continuous camera scanning |
| **Verdict** | **Recommended** | Rejected (Budget & Closed SDK) | Rejected (No Screen & High Cost) | Rejected (Poor Ergonomics & Scan Speed) |

> **Substantiated Advice (Decision 1):** Adopt the **LilyGO T-Display-S3 Touch (`ESP32-S3R8`) + MH-ET LIVE V3.0 (`GM65`) UART 2D scanner** (~€25–€35 BOM). It satisfies `NFR-03` (hands-free auto-sensing scanning) and `NFR-06` (≤ €45 BOM) while delivering full programmable control over on-device GS1 validation, LittleFS offline caching, and dual-core UI smoothness — proving that ProGlove-style picking workflows do not require €1,000+ proprietary hardware.
>
> **Honest Trade-Off Acknowledgment:** Unlike commercial ProGlove units (IP65 drop-rated, industrial E-Ink sunlight readability), our open hardware prototype lacks waterproof industrial sealing and requires a short 2s duplicate-scan cooldown in Auto-Sensing mode — an acceptable trade-off for a Software Engineering PoC.

---

## 3. Decision 2 — Barcode & Pharmaceutical Traceability Standard

| Evaluation Criterion | Option A: GS1 DataMatrix (`(01)(17)(10)(21)`) + Plain SKU Fallback *(Recommended)* | Option B: Plain 1D Code 128 / EAN-13 SKU Only | Option C: UHF RFID Smart Labels |
| :--- | :--- | :--- | :--- |
| **EU Legal Compliance (FMD `2016/161`)** | **Fully aligned** with EU Directive `2011/62/EU` & Regulation `(EU) 2016/161` mandating 2D GS1 DataMatrix Unique Identifiers [4][5][6] | **Non-compliant** — 1D SKU barcodes cannot carry unique pack serials, batch/lot, or expiry dates | Not mandated by EU FMD; pharmaceutical packaging already ships with GS1 DataMatrix |
| **Patient Safety & Recall Auditability** | Enables automatic **expiry date rejection** and **duplicate-serial blocking** per physical box, plus exact recall trails (`picked_units`), matching Poon et al.'s per-unit error reduction (93%–96%) [7] | Cannot detect expired packs or duplicate scans of the same box; cannot trace recalled lots | Fast bulk reading, but risks stray reads from adjacent shelves in dense metal medicine racks |
| **Hardware & Label Cost** | Zero extra hardware cost (`GM65` natively reads GS1 DataMatrix, QR, and Code 128); printable on standard paper via `bwip-js` [2] | Lowest complexity, printable on paper | Expensive UHF readers (€200–€800+) and RFID tags (€0.10–€0.30/box); detuned by liquid vials & metal racks |
| **Verdict** | **Recommended** | Rejected (Unsafe & Non-Compliant) | Rejected (Cost & RF Stray Reads) |

> **Substantiated Advice (Decision 2):** Use **GS1 DataMatrix (`(01)` GTIN, `(17)` Expiry, `(10)` Batch, `(21)` Serial)** as the primary medicine pack format (supporting both raw `0x1D` FNC1 and parenthesized human-readable formats), paired with **Code 128** for shelf locations (`1.1.1.1`) and **QR codes** for Employee Badges (`EMP-001`) and Packing Bins (`PCK-BIN-001`), while preserving **plain SKU fallback** for non-serialized consumables.

---

## 4. Decision 3 — Offline Dead-Zone Storage & Sync Protocol

| Evaluation Criterion | Option A: LittleFS Flash Queue + Stateless Idempotent HTTPS Sync on Core 0 *(Recommended)* | Option B: Persistent WebSockets / MQTT Broker | Option C: Cloud-Only Synchronous REST (No Local Cache) |
| :--- | :--- | :--- | :--- |
| **Behavior in Metal-Rack & Cold-Room Dead Zones (`12–20+ dB` loss)** | **100% uninterrupted picking.** Employees, available bins, orders, tasks, and unsent scan events persist in Flash (`/cloud_queue.jsonl`); header switches cleanly to `OFFLINE(N)` and burst-syncs on reconnect [8] | Connections drop silently inside cold rooms ("half-open sockets"), triggering reconnect storms, broker state mismatches, and battery drain | **Complete workflow freeze** the moment a picker steps into a `2 °C – 8 °C` cold room |
| **Duplicate / Mid-Flight Data Loss Prevention** | Server enforces idempotent `(bootId, seq)` deduplication; wristband trims *only* the exact confirmed event prefix (`trimCloudQueuePrefix`) so scans made mid-HTTP-POST are never dropped | Requires QoS 1/2 persistent broker sessions + complex client outbox reconciliation | Lost requests leave inventory and order status permanently out of sync |
| **Cloudflare Tunnel & Firewall Compatibility** | Standard HTTPS `POST /api/device/sync` works effortlessly over Cloudflare Tunnel (`--protocol http2`) without opening inbound EduCloud ports | Long-lived sockets frequently time out across reverse proxies, university firewalls, and phone hotspots | Works only when signal is uninterrupted |
| **UI Thread Impact on ESP32-S3** | Running TLS/HTTPS on **Core 0** (FreeRTOS task, mutex held `< 1 ms`) leaves **Core 1** 100% lock-free for 60 FPS UI & touch | Background keep-alive timers + TLS reconnects still require dedicated task isolation | Blocks UI on every scan until timeout |
| **Verdict** | **Recommended** | Rejected (Fragile in Dead Zones) | Rejected (Fails `NFR-01`) |

> **Substantiated Advice (Decision 3):** Adopt **LittleFS persistent caching + Core 0 stateless idempotent HTTPS sync** (`POST /api/device/sync` every 3s online, immediate trigger on scan/completion, and automatic prefix-safe queue trimming). The 2–4 second dashboard latency trade-off is negligible for shift supervisors and buys total reliability across cold-room Wi-Fi dropouts.

---

## 5. Decision 4 — Supervisor Dashboard, Client Portal & Label Stack

| Evaluation Criterion | Option A: Flutter Web (Supervisor) + Standalone HTML `/portal` & Offline `bwip-js` `/labels.html` *(Recommended)* | Option B: Retool (Low-Code SaaS Prototype) | Option C: React / Next.js SPA |
| :--- | :--- | :--- | :--- |
| **Control Over Domain Logic & Offline Assets** | **Full code ownership:** Dark Material 3 dashboard, custom hourly productivity chart, built-in **Demo/Mock Mode**, standalone `/portal` with auto cold/ambient split, and 100% offline `/labels.html` served directly by Node.js | Great for rapid initial UI wireframing (used as our functional inspiration!), but locked into cloud SaaS seats, external auth walls, and cannot host an embedded offline demo bundle on EduCloud | Full control, strong ecosystem, though requires configuring separate bundler/router/state libraries |
| **Cross-Platform Reuse & Consistency** | Same Dart codebase compiles cleanly to Web, macOS, iOS, and Android; aligns with existing SE Flutter expertise and keeps zero external runtime dependencies | Web-only SaaS tied to Retool cloud availability | Web-only unless paired with React Native |
| **Evaluator Accessibility (`NFR-07`)** | Served directly from `/` (`server/public/`), `/portal`, and `/labels.html` over public HTTPS with **zero login walls or paid Retool accounts** | Evaluators hit Retool workspace permissions or trial limits | Equally accessible once bundled |
| **Verdict** | **Recommended** | Rejected for Production PoC *(Valuable Inspiration Only)* | Viable Runner-Up |

> **Substantiated Advice (Decision 4):** Translate the proven operational workflows from the initial Retool mockups (`Order-Portal` and `Medicine-Picking-App`) into a **self-hosted Flutter Web Supervisor Panel (`/`)**, a lightweight **standalone HTML/JS Client Order Portal (`/portal`)**, and a **local `bwip-js` Label Suite (`/labels.html`)** served straight from our EduCloud Node.js backend. This eliminates SaaS lock-in, works offline/locally, and gives teachers instant one-click access.

---

## 6. Decision 5 — Backend, Database & Cloud Hosting Strategy

```mermaid
flowchart LR
  subgraph Client["Browser Clients (Zero Install)"]
    SUP["Supervisor Panel (/)"]
    POR["Client Order Portal (/portal)"]
    LAB["GS1/QR Labels (/labels.html)"]
  end
  subgraph Edge["Warehouse Floor (Offline-First)"]
    ESP["ESP32-S3 Wristband + GM65<br/>(LittleFS Cache + Core 0 Sync)"]
  end
  subgraph Cloud["Fontys EduCloud Ubuntu VM (€0)"]
    CF["Cloudflare Tunnel<br/>(--protocol http2, HTTPS)"]
    API["Node.js + Express (:8000)<br/>Static Bundle + REST API"]
    DB[("SQLite (node:sqlite)<br/>12 Relational Tables")]
  end

  SUP & POR & LAB -->|HTTPS| CF
  ESP -->|HTTPS Burst Sync| CF
  CF -->|localhost:8000| API
  API <--> DB
```

| Evaluation Criterion | Option A: Fontys EduCloud Ubuntu VM + Node.js/Express + Built-in `node:sqlite` + Cloudflare Tunnel *(Recommended)* | Option B: Serverless PaaS (Vercel + Turso Cloud SQLite) | Option C: Render / Railway Free Tier | Option D: Firebase / Supabase (BaaS) |
| :--- | :--- | :--- | :--- | :--- |
| **Cold-Start & Demo Stability** | **Always warm (0 ms cold start)** managed via `systemd` (`picker-server` + `picker-tunnel`) | 0.5–2.5s serverless cold starts on infrequent polling | Free instances sleep after 15 min idle (30–60s stalls mid-demo!) | Free tier pauses inactive projects (Supabase) or requires Blaze card (Firebase) |
| **Relational ACID Integrity** | Built-in Node.js `node:sqlite` on local SSD (`< 1 ms` queries) enforces strict foreign keys & atomic transactions across all 12 tables (`orders`, `pick_tasks`, `picked_units`, `inventory`, `pick_bins`, `scan_events`) with zero native C++ `node-gyp` build failures | HTTP-based remote SQL adds 30–120 ms per query | Managed Postgres free tiers expire or cap storage | Firestore NoSQL makes relational joins, bin cooldown locks, and recall queries awkward |
| **EduCloud Outbound / No-VPN Compatibility** | Cloudflare Tunnel forced to **`--protocol http2`** (TCP 443) bypasses university UDP/QUIC firewalls and avoids opening any public inbound ports — reachable from home/campus with **zero VPN and €0 cost** | Public HTTPS out of the box, strict invocation/bandwidth caps | Public HTTPS, strict monthly hours cap | Vendor lock-in |
| **Known Trade-Offs** | Single VM = Single Point of Failure (SPOF); quick-tunnel URL rotates only if `picker-tunnel.service` restarts (mitigated by restarting only `picker-server.service` on code updates) | Easiest initial deploy, harder to guarantee zero cold starts | High risk of sleeping during live grading | Steepest migration cost |
| **Verdict** | **Recommended** | Viable Runner-Up | Rejected (Sleep Risk) | Rejected (NoSQL / Vendor Lock-In) |

> **Substantiated Advice (Decision 5):** Host **Node.js + Express + built-in `node:sqlite`** on our persistent **Fontys EduCloud Ubuntu VM** behind a dedicated **`cloudflared` tunnel (`--protocol http2`)** isolated on port `8000` (separate from other student projects).
>
> **Honest Trade-Off Acknowledgment:** SQLite has a single-writer concurrency ceiling and a single VM is a Single Point of Failure. For a pharmacy PoC with 1–20 pickers, SQLite easily handles hundreds of scans per second, and encapsulating all queries inside `PharmaPickDatabase` (`server/src/db.js`) preserves a clean migration path to PostgreSQL in a multi-warehouse commercial deployment.

---

## 7. Decision 6 — On-Device Embedded Display Engine

| Evaluation Criterion | Option A: `Arduino_GFX` + Double-Buffered `Arduino_Canvas` (8 MB PSRAM) + `U8g2` Proportional Fonts *(Recommended)* | Option B: LVGL (Light and Versatile Graphics Library) | Option C: Direct Unbuffered `Arduino_GFX` Drawing |
| :--- | :--- | :--- | :--- |
| **Visual Smoothness & Flicker** | **Zero redraw flicker:** Entire `320×170` RGB565 frame (`108 KB`) renders in RAM and flushes atomically over 8-bit parallel LCD (`~4 ms`, **60 FPS**), enabling cubic ease-out screen-slide transitions & 1:1 finger-tracking inertia scrolling | Excellent built-in animations, anti-aliased widgets, and scrolling containers | Severe visible blanking flash on every `fillScreen()` redraw; abrupt screen jumps |
| **Typography & Readability (`NFR-02`)** | Native 1:1 PPI (`~190 PPI`) **U8g2 Helvetica** proportional fonts (`helvB08`–`helvB18`) with pixel-accurate `getTextBounds()` centering — only **+12 KB Flash** | Built-in Montserrat anti-aliased fonts, larger Flash/RAM footprint | Default scaled `5×7` bitmap font looks blocky at `2×`/`3×` |
| **Integration Complexity & Build Speed** | Tiny codebase (~750 LOC), zero external config headers (`lv_conf.h`), compiles cleanly on `pioarduino` ESP32-S3 Core 4.0 in ~15 seconds | Steep setup (`lv_conf.h`, input driver callbacks, timer ticks, theme tuning), slower rebuilds, heavier debugging | Simplest code, poorest user experience |
| **Verdict** | **Recommended** | Viable Runner-Up *(Best for Multi-App Commercial Firmware)* | Rejected (Flickery & Blocky) |

> **Substantiated Advice (Decision 6):** Use **double-buffered `Arduino_Canvas`** (leveraging the T-Display-S3's 8 MB OPI PSRAM for two `108 KB` transition snapshots) paired with **U8g2 Helvetica proportional fonts** and **25 kHz flicker-free backlight PWM**. This achieves smartphone-like 60 FPS animations, inertia scrolling, and crisp native-PPI readability without LVGL's heavy configuration overhead.

---

## 8. Consolidated Technical Recommendation Summary

| Decision Area | Recommended Approach | Primary Requirements Satisfied | Key Trade-Off Accepted |
| :--- | :--- | :--- | :--- |
| **Wearable Hardware** | `LilyGO T-Display-S3 Touch` (`ESP32-S3R8`) + `MH-ET LIVE V3.0` (`GM65` UART 2D) | `NFR-03` (Hands-free), `NFR-06` (≤ €45 BOM), `NFR-08` (Portable) | Open prototype enclosure (not IP65 drop/water sealed like ProGlove). |
| **Barcode Standard** | **GS1 DataMatrix** `(01)(17)(10)(21)` + Code 128 locations + QR badges/bins + SKU fallback | `FR-04`, `FR-05`, `NFR-04` (EU FMD compliance & per-pack safety) | Requires preserving raw `0x1D` FNC1 control bytes across UART1. |
| **Offline & Sync Protocol** | `LittleFS` persistent queue + **Core 0** stateless idempotent HTTPS sync (`(bootId, seq)`) | `FR-07`, `NFR-01` (Cold-room dead zones), `NFR-05` (Low bandwidth) | 2–4s dashboard update latency instead of sub-second WebSockets. |
| **Web Frontend & Labels** | **Flutter Web** Supervisor Panel (`/`) + Standalone HTML `/portal` + Offline `bwip-js` `/labels.html` | `FR-09`–`FR-12`, `NFR-07` (Zero-install browser demos) | Re-bundling Flutter web build into `server/public/` on frontend changes. |
| **Backend & Hosting** | **Node.js + Express + `node:sqlite`** on Fontys EduCloud VM + Cloudflare Tunnel (`--protocol http2`) | `NFR-04` (ACID SQL), `NFR-06` (€0 cost), `NFR-07` (No VPN) | Single-VM SPOF & SQLite write ceiling (cleanly isolated for future Postgres). |
| **Embedded UI Engine** | Double-buffered **`Arduino_Canvas`** (PSRAM) + **`U8g2`** Helvetica fonts + 25 kHz PWM | `NFR-02` (60 FPS smooth animations, crisp PPI, zero flicker) | Custom physics/animation code instead of LVGL widget toolkit. |

---

## 9. Verified Technical & Standards Sources

1. **LilyGO T-Display-S3 Hardware Specifications (`ESP32-S3R8`, 16 MB Flash, 8 MB OPI PSRAM, 1.9" 170×320 ST7789 8-bit parallel, CST816 Touch):** https://lilygo.cc/products/t-display-s3
2. **GM65 / MH-ET LIVE V3.0 1D/2D CMOS Barcode Scanner Engine Specifications (`648×488`, 6500K LED, UART/USB, GS1 DataMatrix/QR/Code 128):** https://www.dfrobot.com/
3. **ProGlove MARK Display & Zebra RS5100 Commercial Ergonomics & EU Pricing Benchmarks:** https://proglove.com/ , https://www.posdata.eu/ , https://www.thebarcodecenter.nl/
4. **Directive 2011/62/EU (EU Falsified Medicines Directive — FMD):** https://eur-lex.europa.eu/eli/dir/2011/62/oj
5. **Commission Delegated Regulation (EU) 2016/161 (Safety Features & Unique Identifier Verification):** https://eur-lex.europa.eu/eli/reg_del/2016/161/oj
6. **GS1 Global — GS1 DataMatrix Healthcare Implementation Guideline:** https://www.gs1.org/standards/gs1-datamatrix-guideline
7. **Poon, E. G., et al. (2006).** *Medication dispensing errors and potential adverse drug events before and after implementing bar code technology in the pharmacy.* *Annals of Internal Medicine*, 145(6), 426–434. https://doi.org/10.7326/0003-4819-145-6-200609190-00006
8. **Warehouse RF Attenuation & Cold-Storage Wi-Fi Engineering Studies:** Purple WiFi (https://purple.ai/), The Network Installers (https://thenetworkinstallers.com/), Ruijie Networks (https://www.ruijie.com/)
9. **Arduino_GFX Library (`Arduino_Canvas` Double-Buffered Compositing & U8g2 Font Integration):** https://github.com/moononournation/Arduino_GFX
10. **U8g2 Embedded Proportional Font Library (Helvetica Bitmap Fonts):** https://github.com/olikraus/u8g2
11. **Node.js Built-in `node:sqlite` Module Documentation:** https://nodejs.org/api/sqlite.html
12. **Cloudflare Tunnel (`cloudflared` HTTP/2 Transport Protocol):** https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/

---

## 10. Reflect — Lessons Learned from Research & Advice

> **Reflection at the End of Phase 2 (Advice)**
>
> * **What Objective Comparisons Prevented:** Evaluating options strictly against warehouse pharmacy realities prevented three classic engineering traps: (1) adopting **WebSockets** that silently break inside `2 °C – 8 °C` cold rooms, (2) settling for **1D SKU-only barcodes** that violate EU FMD (`2016/161`) and miss expired packs, and (3) relying on **sleeping free-tier PaaS** or closed **Retool SaaS** workspaces that fail during offline/evaluator demos.
> * **Hardware-Software Co-Design Insight:** Comparing direct unbuffered LCD drawing against PSRAM double-buffered `Arduino_Canvas` + Core 0 background networking showed how much user experience depends on hardware-aware architecture — separating blocking TLS handshakes (Core 0) from 60 FPS touch & animation rendering (Core 1) directly turns an inexpensive €30 microcontroller into a genuinely fluid wearable tool.
> * **Concrete Next Step (Into Phase 3: Design):** With this complete ESP32-S3 + GS1 DataMatrix + LittleFS/Core-0 HTTPS + Flutter Web + Node.js/SQLite + EduCloud Tunnel stack advised and substantiated, Phase 3 (Design) will formalize the wiring schematic, 12-table relational ERD, REST API specification, and 5-screen wristband UX wireframes.
