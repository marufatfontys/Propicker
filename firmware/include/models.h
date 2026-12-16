#pragma once

#include <Arduino.h>
#include <vector>

#include "config.h"

struct PickTask {
  String id;
  String bin;
  String item;
  String barcode;
  int qtyReq = 1;
  int qtyPicked = 0;
  String status = "PENDING";  // PENDING, DONE, EMPTY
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
  String cloudUrl;   // e.g. https://picker.yourdomain.com (blank = Direct SoftAP mode)
  String deviceKey;  // optional X-Device-Key header

  bool hasCloudUrl() const {
    return !cloudUrl.isEmpty();
  }
};

struct AppState {
  std::vector<PickTask> tasks;
  int currentIndex = 0;
  String lastScanned;
  int unsyncedEvents = 0;
  uint32_t lastPollMs = 0;
  bool hasEverSynced = false;

  // EduCloud sync metadata
  CloudConfig cloud;
  String bootId;
  uint32_t nextEventSeq = 1;
  int waveVersion = 0;  // 0 on fresh cloud boot so wristband adopts server's waveVersion
  bool immediateCloudSyncRequested = false;

  // Clock calibration received via GET /api/state?ts=<epochSec> or EduCloud sync
  bool clockSynced = false;
  int64_t epochOffsetSec = 0;

  FeedbackBanner feedback;
  bool uiDirty = true;

  bool isSynced(uint32_t nowMs) const {
    if (!hasEverSynced) {
      return false;
    }
    if (unsyncedEvents > 0) {
      return false;
    }
    return (nowMs - lastPollMs) <= SYNC_LINK_TIMEOUT_MS;
  }

  int64_t currentEpochSec(uint32_t nowMs) const {
    if (!clockSynced) {
      return 0;
    }
    return static_cast<int64_t>(nowMs / 1000UL) + epochOffsetSec;
  }

  void syncClock(int64_t epochSec, uint32_t nowMs) {
    if (epochSec > 1700000000LL) {
      epochOffsetSec = epochSec - static_cast<int64_t>(nowMs / 1000UL);
      clockSynced = true;
    }
  }

  const PickTask* currentTask() const {
    if (tasks.empty()) {
      return nullptr;
    }
    if (currentIndex < 0 || currentIndex >= static_cast<int>(tasks.size())) {
      return nullptr;
    }
    return &tasks[static_cast<size_t>(currentIndex)];
  }

  PickTask* currentTaskMutable() {
    if (tasks.empty()) {
      return nullptr;
    }
    if (currentIndex < 0 || currentIndex >= static_cast<int>(tasks.size())) {
      return nullptr;
    }
    return &tasks[static_cast<size_t>(currentIndex)];
  }

  void selectFirstPendingOrZero() {
    if (tasks.empty()) {
      currentIndex = 0;
      return;
    }
    for (size_t i = 0; i < tasks.size(); ++i) {
      if (tasks[i].status == "PENDING") {
        currentIndex = static_cast<int>(i);
        return;
      }
    }
    currentIndex = 0;
  }

  void advanceToNextPending() {
    if (tasks.empty()) {
      currentIndex = 0;
      return;
    }
    const size_t n = tasks.size();
    for (size_t step = 1; step <= n; ++step) {
      size_t idx = (static_cast<size_t>(currentIndex) + step) % n;
      if (tasks[idx].status == "PENDING") {
        currentIndex = static_cast<int>(idx);
        return;
      }
    }
    // All tasks completed or marked EMPTY — stay on valid index
    currentIndex = (currentIndex + 1) % static_cast<int>(n);
  }

  void cycleNextTask() {
    if (tasks.empty()) {
      currentIndex = 0;
      return;
    }
    currentIndex = (currentIndex + 1) % static_cast<int>(tasks.size());
  }

  void showFeedback(const String& title, const String& detail, uint16_t bgColor, uint32_t nowMs) {
    feedback.active = true;
    feedback.title = title;
    feedback.detail = detail;
    feedback.bgColor = bgColor;
    feedback.expiresAtMs = nowMs + FEEDBACK_BANNER_MS;
    uiDirty = true;
  }
};
