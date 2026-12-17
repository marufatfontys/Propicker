#pragma once

#include <Arduino.h>
#include <freertos/FreeRTOS.h>
#include <freertos/semphr.h>
#include <freertos/task.h>

#include "models.h"

class CloudSyncClient {
 public:
  CloudSyncClient(AppState& state, SemaphoreHandle_t stateMutex);
  void begin();
  void reconnectSta();

 private:
  static void taskEntry(void* arg);
  void taskLoop();
  void doReconnectSta(const String& ssid, const String& pass);
  String buildSyncPayload(uint32_t nowMs, size_t& outEventCount) const;
  bool parseSyncResponse(const String& body, uint32_t nowMs, size_t sentEventCount);

  AppState& state_;
  SemaphoreHandle_t stateMutex_;
  TaskHandle_t taskHandle_ = nullptr;
  volatile bool reconnectRequested_ = false;
  uint32_t lastAttemptMs_ = 0;
  uint32_t lastStaReconnectMs_ = 0;
};
