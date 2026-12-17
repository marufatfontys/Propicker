#pragma once

#include <Arduino.h>
#include <vector>

#include "config.h"

enum class ScreenMode {
  Login,
  ModeSelect,
  OrderQueue,
  BinGate,
  PickRun,
};

enum class PickStage {
  Location,
  Unit,
};

struct EmployeeRecord {
  String code;  // e.g. EMP-001
  String name;  // e.g. M. Chen
};

struct OrderSummary {
  int id = 0;
  String orderNumber;
  String groupName;
  String category;
  String mode;  // "ambient" or "cool"
  int totalQty = 0;
  int pickedQty = 0;
  String binsCsv;
  bool pickingActive = false;
};

struct PickTask {
  int taskId = 0;
  String location;   // e.g. 1.1.1.1
  String sku;        // e.g. PHL-1001
  String gtin;       // 14-digit GS1 GTIN
  String name;       // Medicine name
  int qtyReq = 1;
  int qtyPicked = 0;
  String status = "pending";  // pending, picked, empty
  String batchLot;
  String expiryDate;
};

struct FeedbackBanner {
  bool active = false;
  String title;
  String detail;
  uint16_t bgColor = 0;
  uint32_t expiresAtMs = 0;
};

struct CloudConfig {
  String staSsid;
  String staPass;
  String cloudUrl;
  String deviceKey;

  bool hasCloudUrl() const { return !cloudUrl.isEmpty(); }
};

struct AppState {
  ScreenMode screen = ScreenMode::Login;
  PickStage pickStage = PickStage::Location;

  // Logged-in picker & selected picking zone
  String activePicker;
  String activeEmployeeCode;
  String activeMode;  // "ambient" or "cool"

  // Cached catalog & queue from EduCloud (persisted in LittleFS for offline dead zones)
  std::vector<EmployeeRecord> employees;
  std::vector<String> validBins;
  std::vector<OrderSummary> orders;
  float queueScrollPx = 0.0f;
  float queueScrollVel = 0.0f;
  bool queueScrollTargetActive = false;
  float queueScrollTargetPx = 0.0f;

  // Tactile press highlight state (instant smartphone touch feedback)
  int pressedActionId = 0;       // Cast from UiAction
  int pressedOrderIndex = -1;    // Index within ordersForActiveMode()

  // Currently opened order & its tasks
  int activeOrderId = 0;
  String activeOrderNumber;
  String activeOrderCategory;
  String activeOrderBinsCsv;
  std::vector<PickTask> tasks;
  std::vector<String> pickedSerials;
  int currentTaskIndex = 0;
  bool tasksLoadedForOrder = false;

  // Two-tap EMPTY safety confirmation
  bool emptyConfirmArmed = false;
  uint32_t emptyArmedUntilMs = 0;

  // Auto-return to OrderQueue after order completion celebration
  bool returnToQueuePending = false;
  uint32_t returnToQueueAtMs = 0;

  // Sync, clock, and dead-zone metadata
  String lastScanned;
  int unsyncedEvents = 0;
  uint32_t lastPollMs = 0;
  bool hasEverSynced = false;

  CloudConfig cloud;
  String bootId;
  uint32_t nextEventSeq = 1;
  int waveVersion = 0;
  bool immediateCloudSyncRequested = false;

  bool clockSynced = false;
  int64_t epochOffsetSec = 0;
  String todayIso = "2026-12-16";

  FeedbackBanner feedback;
  bool uiDirty = true;

  bool isSynced(uint32_t nowMs) const {
    if (!hasEverSynced) return false;
    if (unsyncedEvents > 0) return false;
    if (nowMs <= lastPollMs) return true;
    return (nowMs - lastPollMs) <= SYNC_LINK_TIMEOUT_MS;
  }

  int64_t currentEpochSec(uint32_t nowMs) const {
    if (!clockSynced) return 0;
    return static_cast<int64_t>(nowMs / 1000UL) + epochOffsetSec;
  }

  void syncClock(int64_t epochSec, uint32_t nowMs) {
    if (epochSec > 1700000000LL) {
      epochOffsetSec = epochSec - static_cast<int64_t>(nowMs / 1000UL);
      clockSynced = true;
    }
  }

  std::vector<const OrderSummary*> ordersForActiveMode() const {
    std::vector<const OrderSummary*> list;
    for (const auto& o : orders) {
      if (activeMode.isEmpty() || o.mode == activeMode) {
        list.push_back(&o);
      }
    }
    return list;
  }

  int countOrdersForMode(const String& m) const {
    int count = 0;
    for (const auto& o : orders) {
      if (o.mode == m) count++;
    }
    return count;
  }

  bool isKnownBin(const String& code) const {
    String upper = code;
    upper.toUpperCase();
    for (const auto& b : validBins) {
      String bu = b;
      bu.toUpperCase();
      if (bu == upper) return true;
    }
    return false;
  }

  bool orderHasBin(const String& code) const {
    if (activeOrderBinsCsv.isEmpty()) return false;
    String upper = code;
    upper.toUpperCase();
    int start = 0;
    while (start <= static_cast<int>(activeOrderBinsCsv.length())) {
      int comma = activeOrderBinsCsv.indexOf(',', start);
      String token = (comma < 0) ? activeOrderBinsCsv.substring(start)
                                 : activeOrderBinsCsv.substring(start, comma);
      token.trim();
      token.toUpperCase();
      if (token == upper) return true;
      if (comma < 0) break;
      start = comma + 1;
    }
    return false;
  }

  bool hasSerial(const String& serial) const {
    for (const auto& s : pickedSerials) {
      if (s == serial) return true;
    }
    return false;
  }

  const PickTask* currentTask() const {
    if (tasks.empty() || currentTaskIndex < 0 ||
        currentTaskIndex >= static_cast<int>(tasks.size())) {
      return nullptr;
    }
    return &tasks[static_cast<size_t>(currentTaskIndex)];
  }

  PickTask* currentTaskMutable() {
    if (tasks.empty() || currentTaskIndex < 0 ||
        currentTaskIndex >= static_cast<int>(tasks.size())) {
      return nullptr;
    }
    return &tasks[static_cast<size_t>(currentTaskIndex)];
  }

  bool selectNextPendingTask() {
    for (size_t i = 0; i < tasks.size(); ++i) {
      if (tasks[i].status == "pending") {
        currentTaskIndex = static_cast<int>(i);
        pickStage = PickStage::Location;
        emptyConfirmArmed = false;
        return true;
      }
    }
    return false;
  }

  void showFeedback(const String& title, const String& detail, uint16_t bgColor, uint32_t nowMs,
                    uint32_t durationMs = FEEDBACK_BANNER_MS) {
    feedback.active = true;
    feedback.title = title;
    feedback.detail = detail;
    feedback.bgColor = bgColor;
    feedback.expiresAtMs = nowMs + durationMs;
    uiDirty = true;
  }
};
