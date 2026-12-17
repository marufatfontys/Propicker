#include <Arduino.h>
#include <WiFi.h>
#include <esp_system.h>

#include "cloud_sync.h"
#include "config.h"
#include "display_ui.h"
#include "gs1_parser.h"
#include "models.h"
#include "scanner.h"
#include "storage.h"
#include "touch_cst816.h"
#include "web_api.h"

namespace {

AppState g_state;
DisplayUI g_display;
TouchCST816 g_touch;
BarcodeScanner g_scanner;
WebApiServer g_webApi(g_state);
CloudSyncClient g_cloudSync(g_state);

bool g_lastBtnHigh = true;
uint32_t g_lastBtnPressMs = 0;
bool g_lastRenderedSynced = false;

String makeBootId() {
  char buf[24];
  snprintf(buf, sizeof(buf), "esp32-%08lx", static_cast<unsigned long>(esp_random()));
  return String(buf);
}

void queueEvent(
    const String& type,
    int orderId,
    const String& orderNumber,
    int taskId,
    const String& bin,
    const String& item,
    const String& barcode,
    const String& detail,
    uint32_t nowMs,
    const String& gtin = "",
    const String& batch = "",
    const String& expiry = "",
    const String& serial = "") {
  const bool offlineNow = !g_state.isSynced(nowMs);
  const uint32_t seq = g_state.nextEventSeq++;

  Storage::appendEventJsonl(
      seq, type, orderId, orderNumber, taskId,
      bin, item, barcode, detail, g_state.activePicker,
      gtin, batch, expiry, serial,
      g_state.currentEpochSec(nowMs), nowMs, offlineNow);

  g_state.unsyncedEvents++;
  Storage::saveMeta(g_state.unsyncedEvents, g_state.waveVersion);
  if (g_state.cloud.hasCloudUrl()) {
    g_state.immediateCloudSyncRequested = true;
  }
  g_state.uiDirty = true;
}

void finishOrderAndReturnToQueue(uint32_t nowMs) {
  String doneNumber = g_state.activeOrderNumber;
  int doneId = g_state.activeOrderId;

  // Remove completed order from local cached queue immediately
  for (auto it = g_state.orders.begin(); it != g_state.orders.end(); ++it) {
    if (it->id == doneId) {
      g_state.orders.erase(it);
      break;
    }
  }

  g_state.activeOrderId = 0;
  g_state.activeOrderNumber = "";
  g_state.activeOrderBinsCsv = "";
  g_state.tasks.clear();
  g_state.pickedSerials.clear();
  g_state.tasksLoadedForOrder = false;
  g_state.emptyConfirmArmed = false;

  g_state.returnToQueuePending = true;
  g_state.returnToQueueAtMs = nowMs + ORDER_DONE_BANNER_MS;
  g_state.immediateCloudSyncRequested = true;
  g_state.showFeedback("ORDER COMPLETE!", doneNumber + " -> Returning to queue",
                       UiColors::GREEN, nowMs, ORDER_DONE_BANNER_MS);
  Serial.printf("[PharmaPick] Order %s complete — returning to queue\n", doneNumber.c_str());
}

void openOrderFromQueueRow(int rowOffset, uint32_t nowMs) {
  auto list = g_state.ordersForActiveMode();
  const int maxOffset = max(0, static_cast<int>(list.size()) - 3);
  const int offset = constrain(g_state.queueScrollOffset, 0, maxOffset);
  size_t idx = static_cast<size_t>(offset + rowOffset);
  if (idx >= list.size()) return;

  const OrderSummary* chosen = list[idx];
  g_state.activeOrderId = chosen->id;
  g_state.activeOrderNumber = chosen->orderNumber;
  g_state.activeOrderCategory = chosen->category;
  g_state.activeOrderBinsCsv = chosen->binsCsv;
  g_state.tasks.clear();
  g_state.pickedSerials.clear();
  g_state.currentTaskIndex = 0;
  g_state.pickStage = PickStage::Location;
  g_state.tasksLoadedForOrder = false;
  g_state.emptyConfirmArmed = false;
  g_state.screen = ScreenMode::BinGate;
  g_state.immediateCloudSyncRequested = true;  // Prefetch walk-ordered tasks while user scans bin!
  g_state.uiDirty = true;
  Serial.printf("[PharmaPick] Opened order %s (id=%d)\n",
                chosen->orderNumber.c_str(), chosen->id);
}

void handleLoginScan(const String& code, uint32_t nowMs) {
  String upper = code;
  upper.toUpperCase();

  String matchedName;
  String matchedCode;
  for (const auto& emp : g_state.employees) {
    String empUpper = emp.code;
    empUpper.toUpperCase();
    if (empUpper == upper) {
      matchedName = emp.name;
      matchedCode = emp.code;
      break;
    }
  }

  // Also accept generic "EMP:<name>" QR badges for custom demos
  if (matchedName.isEmpty() && upper.startsWith("EMP:")) {
    matchedCode = code;
    matchedName = code.substring(4);
    matchedName.trim();
  }

  if (matchedName.isEmpty()) {
    g_state.showFeedback("INVALID BADGE", "Got " + code + " (Scan EMP-001..003)", UiColors::RED, nowMs);
    return;
  }

  g_state.activeEmployeeCode = matchedCode;
  g_state.activePicker = matchedName;
  g_state.screen = ScreenMode::ModeSelect;
  queueEvent("LOGIN", 0, "", 0, "-", matchedName, matchedCode, "Logged in via Employee QR", nowMs);
  g_state.showFeedback("WELCOME", matchedName + " logged in", UiColors::GREEN, nowMs, 1400);
  Serial.printf("[PharmaPick] Employee login: %s (%s)\n", matchedName.c_str(), matchedCode.c_str());
}

void handleBinGateScan(const String& code, uint32_t nowMs) {
  String upper = code;
  upper.toUpperCase();

  bool resuming = !g_state.activeOrderBinsCsv.isEmpty();
  if (resuming) {
    if (!g_state.orderHasBin(upper)) {
      g_state.showFeedback("WRONG BIN", "Expected " + g_state.activeOrderBinsCsv, UiColors::RED, nowMs);
      return;
    }
  } else {
    if (!g_state.isKnownBin(upper)) {
      g_state.showFeedback("UNKNOWN BIN", "Scan PCK-BIN-001..020", UiColors::RED, nowMs);
      return;
    }
    g_state.activeOrderBinsCsv = upper;
  }

  g_state.screen = ScreenMode::PickRun;
  g_state.pickStage = PickStage::Location;
  queueEvent("BIN_CLAIMED", g_state.activeOrderId, g_state.activeOrderNumber, 0,
             upper, g_state.activeOrderNumber, upper,
             resuming ? "Resumed with existing bin" : "Claimed packing bin", nowMs);
  g_state.showFeedback("BIN ASSIGNED", upper + " -> " + g_state.activeOrderNumber,
                       UiColors::GREEN, nowMs, 1300);
}

void handlePickRunScan(const String& code, uint32_t nowMs) {
  PickTask* task = g_state.currentTaskMutable();
  if (!task || !g_state.tasksLoadedForOrder) {
    g_state.showFeedback("LOADING ORDER", "Waiting for order lines...", UiColors::AMBER_DARK, nowMs);
    return;
  }

  String upper = code;
  upper.toUpperCase();

  // Stage 1: Verify Storage Location Barcode (e.g., 1.1.1.1)
  if (g_state.pickStage == PickStage::Location) {
    String expectedLoc = task->location;
    expectedLoc.toUpperCase();
    if (upper == expectedLoc) {
      g_state.pickStage = PickStage::Unit;
      g_state.showFeedback("LOCATION OK", task->location + " -> Scan medicine pack",
                           UiColors::GREEN, nowMs, 1200);
      return;
    }

    if (Gs1Parser::looksLikeGs1(code)) {
      g_state.showFeedback("SCAN LOC FIRST", "Go to " + task->location + " first!", UiColors::RED, nowMs);
    } else {
      queueEvent("WRONG_SCAN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
                 task->location, task->name, code, "Wrong location (expected " + task->location + ")", nowMs);
      g_state.showFeedback("WRONG LOCATION", "Expected " + task->location, UiColors::RED, nowMs);
    }
    return;
  }

  // Stage 2: Verify Physical Pack (GS1 DataMatrix OR Plain SKU)
  bool isGs1 = Gs1Parser::looksLikeGs1(code);
  Gs1Pack pack;
  if (isGs1) {
    pack = Gs1Parser::parse(code);
    if (!pack.valid) {
      queueEvent("WRONG_SCAN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
                 task->location, task->name, code, "Malformed GS1 DataMatrix", nowMs);
      g_state.showFeedback("BAD GS1 SCAN", "Rescan DataMatrix label", UiColors::RED, nowMs);
      return;
    }

    String expectedGtin = task->gtin;
    expectedGtin.toUpperCase();
    if (!expectedGtin.isEmpty() && pack.gtin != expectedGtin) {
      queueEvent("WRONG_SCAN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
                 task->location, task->name, code,
                 "Wrong GTIN " + pack.gtin + " (expected " + task->sku + ")", nowMs);
      g_state.showFeedback("WRONG PRODUCT", "Expected " + task->sku, UiColors::RED, nowMs);
      return;
    }

    if (Gs1Parser::isExpired(pack.expiry, g_state.todayIso)) {
      queueEvent("WRONG_SCAN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
                 task->location, task->name, code,
                 "Expired pack: " + pack.expiry, nowMs);
      g_state.showFeedback("EXPIRED PACK!", "Exp " + pack.expiry + " REJECTED", UiColors::RED, nowMs, 2800);
      return;
    }

    if (g_state.hasSerial(pack.serial)) {
      queueEvent("WRONG_SCAN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
                 task->location, task->name, code,
                 "Duplicate serial " + pack.serial, nowMs);
      g_state.showFeedback("DUPLICATE SERIAL", pack.serial + " already scanned", UiColors::RED, nowMs);
      return;
    }
  } else {
    String expectedSku = task->sku;
    expectedSku.toUpperCase();
    if (upper != expectedSku) {
      queueEvent("WRONG_SCAN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
                 task->location, task->name, code,
                 "SKU mismatch (expected " + task->sku + ")", nowMs);
      g_state.showFeedback("WRONG SKU", "Expected " + task->sku, UiColors::RED, nowMs);
      return;
    }
  }

  // Valid pack confirmed!
  task->qtyPicked++;
  bool lineDone = (task->qtyPicked >= task->qtyReq);
  if (lineDone) {
    task->qtyPicked = task->qtyReq;
    task->status = "picked";
  }
  if (pack.valid) {
    g_state.pickedSerials.push_back(pack.serial);
  }
  Storage::saveTasks(g_state.tasks);

  String detail = "Qty " + String(task->qtyPicked) + "/" + String(task->qtyReq);
  if (pack.valid) detail += " · " + pack.serial;

  queueEvent("PICKED", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
             task->location, task->name, code, detail, nowMs,
             pack.valid ? pack.gtin : "",
             pack.valid ? pack.batch : "",
             pack.valid ? pack.expiry : "",
             pack.valid ? pack.serial : "");

  if (lineDone) {
    if (g_state.selectNextPendingTask()) {
      g_state.showFeedback("LINE COMPLETE", "Next loc: " + g_state.currentTask()->location,
                           UiColors::GREEN, nowMs, 1400);
    } else {
      finishOrderAndReturnToQueue(nowMs);
    }
  } else {
    g_state.showFeedback("PACK OK", detail, UiColors::GREEN, nowMs, 1100);
  }
}

void handleScannedBarcode(const String& code, uint32_t nowMs) {
  g_display.markActivityAndWake(nowMs);
  g_state.lastScanned = code;

  switch (g_state.screen) {
    case ScreenMode::Login:
      handleLoginScan(code, nowMs);
      break;
    case ScreenMode::BinGate:
      handleBinGateScan(code, nowMs);
      break;
    case ScreenMode::PickRun:
      handlePickRunScan(code, nowMs);
      break;
    default:
      g_state.showFeedback("SCANNED", code, UiColors::CYAN_DARK, nowMs, 1200);
      break;
  }
}

void handleEmptyButton(uint32_t nowMs) {
  PickTask* task = g_state.currentTaskMutable();
  if (!task || !g_state.tasksLoadedForOrder) return;

  if (!g_state.emptyConfirmArmed || nowMs > g_state.emptyArmedUntilMs) {
    g_state.emptyConfirmArmed = true;
    g_state.emptyArmedUntilMs = nowMs + EMPTY_CONFIRM_WINDOW_MS;
    g_state.uiDirty = true;
    return;
  }

  g_state.emptyConfirmArmed = false;
  task->status = "empty";
  Storage::saveTasks(g_state.tasks);

  queueEvent("EMPTY_BIN", g_state.activeOrderId, g_state.activeOrderNumber, task->taskId,
             task->location, task->name, task->sku, "Box empty — skipped on wristband", nowMs);

  if (g_state.selectNextPendingTask()) {
    g_state.showFeedback("BOX EMPTY LOGGED", "Next loc: " + g_state.currentTask()->location,
                         UiColors::AMBER_DARK, nowMs, 1600);
  } else {
    finishOrderAndReturnToQueue(nowMs);
  }
}

void handleManualBackupScan(uint32_t nowMs) {
  g_display.markActivityAndWake(nowMs);
  g_scanner.triggerManualScan();
  g_state.showFeedback("SCANNING...", "Backup trigger (~T.) sent", UiColors::CYAN_DARK, nowMs, 1000);
}

void pollPhysicalButton(uint32_t nowMs) {
  bool high = (digitalRead(BTN_RIGHT) == HIGH);
  if (g_lastBtnHigh && !high && (nowMs - g_lastBtnPressMs) >= BTN_DEBOUNCE_MS) {
    g_lastBtnPressMs = nowMs;
    handleManualBackupScan(nowMs);
  }
  g_lastBtnHigh = high;
}

void scrollOrderQueue(int delta) {
  auto list = g_state.ordersForActiveMode();
  const int maxOffset = max(0, static_cast<int>(list.size()) - 3);
  int next = constrain(g_state.queueScrollOffset + delta, 0, maxOffset);
  if (next != g_state.queueScrollOffset) {
    g_state.queueScrollOffset = next;
    g_state.uiDirty = true;
    Serial.printf("[Touch] OrderQueue scroll -> %d/%d\n", next, maxOffset);
  }
}

void pollTouchActions(uint32_t nowMs) {
  TouchEvent ev;
  if (!g_touch.pollEvent(ev, nowMs)) return;

  if (g_display.markActivityAndWake(nowMs)) {
    g_state.uiDirty = true;
    return;
  }

  // Handle swipe/drag gestures
  if (ev.type == TouchEventType::SwipeUp) {
    if (g_state.screen == ScreenMode::OrderQueue) {
      scrollOrderQueue(+1);  // Finger moves up -> scroll down through list (phone-style)
    }
    return;
  }
  if (ev.type == TouchEventType::SwipeDown) {
    if (g_state.screen == ScreenMode::OrderQueue) {
      scrollOrderQueue(-1);  // Finger moves down -> scroll up through list
    }
    return;
  }
  if (ev.type == TouchEventType::SwipeRight) {
    if (g_state.screen == ScreenMode::OrderQueue) {
      g_state.screen = ScreenMode::ModeSelect;
      g_state.uiDirty = true;
    } else if (g_state.screen == ScreenMode::BinGate) {
      g_state.activeOrderId = 0;
      g_state.activeOrderNumber = "";
      g_state.screen = ScreenMode::OrderQueue;
      g_state.uiDirty = true;
    }
    return;
  }
  if (ev.type != TouchEventType::Tap) return;

  UiAction action = g_display.hitTest(ev.x, ev.y, g_state.screen);
  switch (action) {
    case UiAction::Brightness:
      g_display.cycleBrightness(nowMs);
      g_state.uiDirty = true;
      break;
    case UiAction::Scan:
      handleManualBackupScan(nowMs);
      break;
    case UiAction::ModeAmbient:
      g_state.activeMode = "ambient";
      g_state.queueScrollOffset = 0;
      g_state.screen = ScreenMode::OrderQueue;
      g_state.immediateCloudSyncRequested = true;
      g_state.uiDirty = true;
      break;
    case UiAction::ModeCool:
      g_state.activeMode = "cool";
      g_state.queueScrollOffset = 0;
      g_state.screen = ScreenMode::OrderQueue;
      g_state.immediateCloudSyncRequested = true;
      g_state.uiDirty = true;
      break;
    case UiAction::Logout:
      g_state.activePicker = "";
      g_state.activeEmployeeCode = "";
      g_state.activeMode = "";
      g_state.activeOrderId = 0;
      g_state.screen = ScreenMode::Login;
      g_state.immediateCloudSyncRequested = true;
      g_state.uiDirty = true;
      break;
    case UiAction::SyncNow:
      g_state.immediateCloudSyncRequested = true;
      g_state.showFeedback("SYNCING...", "Refreshing EduCloud queue", UiColors::CYAN_DARK, nowMs, 900);
      break;
    case UiAction::BackToMode:
      g_state.screen = ScreenMode::ModeSelect;
      g_state.uiDirty = true;
      break;
    case UiAction::BackToQueue:
      g_state.activeOrderId = 0;
      g_state.activeOrderNumber = "";
      g_state.screen = ScreenMode::OrderQueue;
      g_state.uiDirty = true;
      break;
    case UiAction::QueuePrev:
      scrollOrderQueue(-1);
      break;
    case UiAction::QueueNext:
      scrollOrderQueue(+1);
      break;
    case UiAction::QueueRow0:
      openOrderFromQueueRow(0, nowMs);
      break;
    case UiAction::QueueRow1:
      openOrderFromQueueRow(1, nowMs);
      break;
    case UiAction::QueueRow2:
      openOrderFromQueueRow(2, nowMs);
      break;
    case UiAction::Empty:
      handleEmptyButton(nowMs);
      break;
    case UiAction::StopOrder:
      if (g_state.activeOrderId > 0) {
        queueEvent("STOP_PICKING", g_state.activeOrderId, g_state.activeOrderNumber, 0,
                   g_state.activeOrderBinsCsv, g_state.activeOrderNumber, "",
                   "Stopped picking on wristband (60s cooldown)", nowMs);
      }
      g_state.activeOrderId = 0;
      g_state.activeOrderNumber = "";
      g_state.tasks.clear();
      g_state.tasksLoadedForOrder = false;
      g_state.emptyConfirmArmed = false;
      g_state.screen = ScreenMode::OrderQueue;
      g_state.uiDirty = true;
      break;
    case UiAction::None:
      break;
  }
}

String g_serialBuf;

void pollSerialCommands(uint32_t nowMs) {
  while (Serial.available() > 0) {
    char c = static_cast<char>(Serial.read());
    if (c == '\r') continue;
    if (c != '\n') {
      if (g_serialBuf.length() < 320) g_serialBuf += c;
      continue;
    }

    String cmd = g_serialBuf;
    g_serialBuf = "";
    cmd.trim();
    if (cmd.isEmpty()) continue;

    if (cmd == "STATUS") {
      Serial.printf("[STATUS] AP='%s' (%s) clients=%u | STA='%s' connected=%d IP=%s | URL='%s' | synced=%d\n",
                    WiFi.softAPSSID().c_str(),
                    WiFi.softAPIP().toString().c_str(),
                    WiFi.softAPgetStationNum(),
                    g_state.cloud.staSsid.c_str(),
                    WiFi.status() == WL_CONNECTED ? 1 : 0,
                    WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString().c_str() : "-",
                    g_state.cloud.cloudUrl.c_str(),
                    g_state.isSynced(nowMs) ? 1 : 0);
    } else if (cmd == "SCAN") {
      Serial.println("[SCAN] Scanning 2.4 GHz Wi-Fi networks...");
      int n = WiFi.scanNetworks(false, false);
      Serial.printf("[SCAN] Found %d networks:\n", n);
      for (int i = 0; i < n; ++i) {
        Serial.printf("  %d: '%s' (%d dBm, ch %d)\n",
                      i + 1, WiFi.SSID(i).c_str(), WiFi.RSSI(i), WiFi.channel(i));
      }
      WiFi.scanDelete();
    } else if (cmd.startsWith("CFG|")) {
      int p1 = cmd.indexOf('|', 4);
      if (p1 > 4) {
        String ssid = cmd.substring(4, p1);
        int p2 = cmd.indexOf('|', p1 + 1);
        String pass = (p2 > 0) ? cmd.substring(p1 + 1, p2) : cmd.substring(p1 + 1);
        String url  = (p2 > 0) ? cmd.substring(p2 + 1) : g_state.cloud.cloudUrl;
        ssid.trim();
        url.trim();
        while (url.endsWith("/")) url.remove(url.length() - 1);
        if (url.isEmpty()) url = DEFAULT_CLOUD_URL;

        g_state.cloud.staSsid = ssid;
        if (!pass.isEmpty()) g_state.cloud.staPass = pass;
        g_state.cloud.cloudUrl = url;
        Storage::saveCloudConfig(g_state.cloud);
        g_state.immediateCloudSyncRequested = true;
        g_state.uiDirty = true;
        Serial.printf("[CFG] Saved STA='%s' URL='%s'. Reconnecting...\n",
                      g_state.cloud.staSsid.c_str(), g_state.cloud.cloudUrl.c_str());
        g_cloudSync.reconnectSta();
      } else {
        Serial.println("[CFG] Usage: CFG|<ssid>|<pass>|<cloudUrl>");
      }
    } else if (cmd == "REBOOT") {
      Serial.println("[SYS] Rebooting...");
      delay(100);
      ESP.restart();
    } else if (cmd == "APTEST") {
      WiFi.mode(WIFI_AP);
      delay(150);
      bool ok = WiFi.softAP(AP_SSID, AP_PASS, 11, 0, 4);
      delay(150);
      WiFi.setTxPower(WIFI_POWER_8_5dBm);
      Serial.printf("[APTEST] WIFI_AP ch11 ok=%d SSID='%s' IP=%s TX=%d\n",
                    ok ? 1 : 0, WiFi.softAPSSID().c_str(),
                    WiFi.softAPIP().toString().c_str(),
                    static_cast<int>(WiFi.getTxPower()));
    } else if (cmd.startsWith("TX|")) {
      int p = cmd.substring(3).toInt();
      WiFi.setTxPower(static_cast<wifi_power_t>(p));
      Serial.printf("[TX] Set TX=%d (actual=%d)\n", p, static_cast<int>(WiFi.getTxPower()));
    }
  }
}

}  // namespace

void setup() {
  pinMode(PIN_POWER_ON, OUTPUT);
  digitalWrite(PIN_POWER_ON, HIGH);
  pinMode(BTN_RIGHT, INPUT_PULLUP);

  Serial.begin(115200);
  delay(200);
  Serial.println("\n=== PharmaPick ESP32-S3 Wearable Wristband ===");

  const uint32_t nowMs = millis();
  g_state.bootId = makeBootId();

  Storage::init();
  Storage::loadEmployeesOrSeed(g_state.employees);
  Storage::loadBinsOrSeed(g_state.validBins);
  Storage::loadOrdersOrSeed(g_state.orders);
  Storage::loadMeta(g_state.unsyncedEvents, g_state.waveVersion);
  Storage::loadCloudConfig(g_state.cloud);
  if (g_state.cloud.cloudUrl.isEmpty() && strlen(DEFAULT_CLOUD_URL) > 0) {
    g_state.cloud.cloudUrl = DEFAULT_CLOUD_URL;
  }

  g_display.begin(nowMs);
  g_touch.begin();
  g_scanner.begin();

  g_webApi.setOnConfigUpdated([]() { g_cloudSync.reconnectSta(); });
  g_webApi.begin();
  g_cloudSync.begin();

  g_lastRenderedSynced = g_state.isSynced(nowMs);
  g_display.render(g_state, nowMs);
  g_state.uiDirty = false;
}

void loop() {
  uint32_t nowMs = millis();

  pollSerialCommands(nowMs);
  g_webApi.handleClient();
  g_cloudSync.loop(nowMs);
  nowMs = millis();  // Refresh after potentially blocking HTTPS sync so timers/sync checks stay accurate
  pollPhysicalButton(nowMs);
  pollTouchActions(nowMs);

  String scannedCode;
  if (g_scanner.pollBarcode(scannedCode, nowMs)) {
    handleScannedBarcode(scannedCode, nowMs);
  }

  // Auto-disarm two-tap EMPTY confirmation after 4s
  if (g_state.emptyConfirmArmed && nowMs >= g_state.emptyArmedUntilMs) {
    g_state.emptyConfirmArmed = false;
    g_state.uiDirty = true;
  }

  // Auto-return to Order Queue once order-complete banner finishes
  if (g_state.returnToQueuePending && nowMs >= g_state.returnToQueueAtMs) {
    g_state.returnToQueuePending = false;
    g_state.screen = ScreenMode::OrderQueue;
    g_state.queueScrollOffset = 0;
    g_state.immediateCloudSyncRequested = true;
    g_state.uiDirty = true;
  }

  if (g_state.feedback.active && nowMs >= g_state.feedback.expiresAtMs) {
    g_state.feedback.active = false;
    g_state.uiDirty = true;
  }

  const bool syncedNow = g_state.isSynced(nowMs);
  if (syncedNow != g_lastRenderedSynced) {
    g_lastRenderedSynced = syncedNow;
    g_state.uiDirty = true;
  }

  bool wasDimmed = g_display.isDimmed();
  g_display.updateIdleDim(nowMs);
  if (!wasDimmed && g_display.isDimmed()) {
    g_state.uiDirty = true;
  }

  if (g_state.uiDirty) {
    g_display.render(g_state, nowMs);
    g_state.uiDirty = false;
  }
}
