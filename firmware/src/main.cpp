#include <Arduino.h>
#include <esp_system.h>

#include "cloud_sync.h"
#include "config.h"
#include "display_ui.h"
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
  snprintf(buf, sizeof(buf), "esp32-%08lx",
           static_cast<unsigned long>(esp_random()));
  return String(buf);
}

void recordEvent(
    const String& type,
    const String& taskId,
    const String& bin,
    const String& item,
    const String& barcode,
    const String& detail,
    uint32_t nowMs) {
  const bool offlineNow = !g_state.isSynced(nowMs);
  const uint32_t seq = g_state.nextEventSeq++;

  Storage::appendEventJsonl(
      seq,
      type,
      taskId,
      bin,
      item,
      barcode,
      detail,
      g_state.currentEpochSec(nowMs),
      nowMs,
      offlineNow);

  g_state.unsyncedEvents++;
  Storage::saveMeta(g_state.unsyncedEvents, g_state.waveVersion);
  if (g_state.cloud.hasCloudUrl()) {
    g_state.immediateCloudSyncRequested = true;
  }
  g_state.uiDirty = true;
}

void handleScannedBarcode(const String& code, uint32_t nowMs) {
  g_display.markActivityAndWake(nowMs);
  g_state.lastScanned = code;

  PickTask* task = g_state.currentTaskMutable();
  if (!task) {
    recordEvent("WRONG_SCAN", "", "-", "No Active Wave", code,
                "Scanned while no pick task was loaded", nowMs);
    g_state.showFeedback("NO ACTIVE TASK", "Code: " + code, UiColors::RED, nowMs);
    Serial.printf("[Picker] Scan '%s' ignored — no active task\n", code.c_str());
    return;
  }

  if (task->status == "PENDING" && code == task->barcode) {
    task->qtyPicked++;
    bool completed = (task->qtyPicked >= task->qtyReq);
    if (completed) {
      task->qtyPicked = task->qtyReq;
      task->status = "DONE";
    }

    String pickedId = task->id;
    String pickedBin = task->bin;
    String pickedItem = task->item;
    String detail = "Qty " + String(task->qtyPicked) + "/" + String(task->qtyReq) +
                    (completed ? " (Task DONE)" : "");

    Storage::saveTasks(g_state.tasks);
    recordEvent("PICKED", pickedId, pickedBin, pickedItem, code, detail, nowMs);

    if (completed) {
      g_state.advanceToNextPending();
      g_state.showFeedback("BIN COMPLETE", pickedBin + " -> Next task", UiColors::GREEN, nowMs);
    } else {
      g_state.showFeedback("PICKED OK", pickedBin + " (" + detail + ")", UiColors::GREEN, nowMs);
    }
    Serial.printf("[Picker] PICKED %s (%s)\n", pickedBin.c_str(), detail.c_str());
  } else {
    String expected = (task->status == "PENDING") ? ("Expected " + task->barcode)
                                                  : ("Task already " + task->status);
    recordEvent("WRONG_SCAN", task->id, task->bin, task->item, code, expected, nowMs);
    g_state.showFeedback("WRONG SCAN", "Got " + code + " | " + expected, UiColors::RED, nowMs);
    Serial.printf("[Picker] WRONG_SCAN got='%s' (%s)\n", code.c_str(), expected.c_str());
  }
}

void handleEmptyBinAction(uint32_t nowMs) {
  PickTask* task = g_state.currentTaskMutable();
  if (!task) {
    return;
  }

  task->status = "EMPTY";
  String emptyId = task->id;
  String emptyBin = task->bin;
  String emptyItem = task->item;
  String emptyBarcode = task->barcode;

  Storage::saveTasks(g_state.tasks);
  recordEvent("EMPTY_BIN", emptyId, emptyBin, emptyItem, emptyBarcode,
              "Flagged empty on wristband", nowMs);

  g_state.advanceToNextPending();
  g_state.showFeedback("EMPTY BIN FLAGGED", emptyBin + " logged for restock",
                       UiColors::AMBER_DARK, nowMs);
  Serial.printf("[Picker] EMPTY_BIN flagged on %s\n", emptyBin.c_str());
}

void handleManualBackupScan(uint32_t nowMs) {
  g_display.markActivityAndWake(nowMs);
  g_scanner.triggerManualScan();
  g_state.showFeedback("SCANNING...", "Backup trigger (~T.) sent", UiColors::CYAN_DARK, nowMs);
}

void pollPhysicalButton(uint32_t nowMs) {
  bool high = (digitalRead(BTN_RIGHT) == HIGH);
  if (g_lastBtnHigh && !high && (nowMs - g_lastBtnPressMs) >= BTN_DEBOUNCE_MS) {
    g_lastBtnPressMs = nowMs;
    handleManualBackupScan(nowMs);
  }
  g_lastBtnHigh = high;
}

void pollTouchActions(uint32_t nowMs) {
  int16_t tx = 0;
  int16_t ty = 0;
  if (!g_touch.pollTap(tx, ty, nowMs)) {
    return;
  }

  // Wake-on-first-tap safety: swallow touch that woke a dimmed display
  if (g_display.markActivityAndWake(nowMs)) {
    g_state.uiDirty = true;
    return;
  }

  UiAction action = g_display.hitTest(tx, ty);
  switch (action) {
    case UiAction::Brightness:
      g_display.cycleBrightness(nowMs);
      g_state.uiDirty = true;
      break;
    case UiAction::Scan:
      handleManualBackupScan(nowMs);
      break;
    case UiAction::Next:
      g_state.cycleNextTask();
      g_state.uiDirty = true;
      break;
    case UiAction::Empty:
      handleEmptyBinAction(nowMs);
      break;
    case UiAction::None:
      break;
  }
}

}  // namespace

void setup() {
  // Drive PIN_POWER_ON HIGH immediately so LilyGO T-Display-S3 stays powered on battery/power bank
  pinMode(PIN_POWER_ON, OUTPUT);
  digitalWrite(PIN_POWER_ON, HIGH);

  pinMode(BTN_RIGHT, INPUT_PULLUP);

  Serial.begin(115200);
  delay(200);
  Serial.println("\n=== ProGlove-Style Wearable Order-Picking Scanner (ESP32-S3) ===");

  const uint32_t nowMs = millis();
  g_state.bootId = makeBootId();

  Storage::init();
  Storage::loadTasksOrSeedDemo(g_state.tasks);
  g_state.selectFirstPendingOrZero();
  Storage::loadMeta(g_state.unsyncedEvents, g_state.waveVersion);
  Storage::loadCloudConfig(g_state.cloud);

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
  const uint32_t nowMs = millis();

  // 1. Handle local SoftAP REST API & http://192.168.4.1/ setup portal
  g_webApi.handleClient();

  // 2. Sync with Fontys EduCloud / Cloudflare Tunnel over HTTPS (if configured)
  g_cloudSync.loop(nowMs);

  // 3. Physical BTN_RIGHT backup trigger
  pollPhysicalButton(nowMs);

  // 4. Capacitive touch actions (BL:%, SCAN, NEXT, EMPTY)
  pollTouchActions(nowMs);

  // 5. Primary auto-sensing + manual UART1 barcode reception
  String scannedCode;
  if (g_scanner.pollBarcode(scannedCode, nowMs)) {
    handleScannedBarcode(scannedCode, nowMs);
  }

  // 6. Auto-expire temporary feedback overlay
  if (g_state.feedback.active && nowMs >= g_state.feedback.expiresAtMs) {
    g_state.feedback.active = false;
    g_state.uiDirty = true;
  }

  // 7. Auto-update header badge when transitioning between SYNCED and OFFLINE(N)
  const bool syncedNow = g_state.isSynced(nowMs);
  if (syncedNow != g_lastRenderedSynced) {
    g_lastRenderedSynced = syncedNow;
    g_state.uiDirty = true;
  }

  // 8. 20-second idle auto-dimming
  bool wasDimmed = g_display.isDimmed();
  g_display.updateIdleDim(nowMs);
  if (!wasDimmed && g_display.isDimmed()) {
    g_state.uiDirty = true;
  }

  // 9. Redraw screen only when state changed
  if (g_state.uiDirty) {
    g_display.render(g_state, nowMs);
    g_state.uiDirty = false;
  }
}
