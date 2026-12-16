#pragma once

#include <Arduino.h>

#include "models.h"

class CloudSyncClient {
 public:
  explicit CloudSyncClient(AppState& state);
  void begin();
  void loop(uint32_t nowMs);
  void reconnectSta();

 private:
  bool performSync(uint32_t nowMs);
  String buildSyncPayload(uint32_t nowMs) const;
  bool parseSyncResponse(const String& body, uint32_t nowMs);

  AppState& state_;
  uint32_t lastAttemptMs_ = 0;
  uint32_t lastStaReconnectMs_ = 0;
};
