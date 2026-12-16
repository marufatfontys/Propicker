#pragma once

#include <Arduino.h>
#include <WebServer.h>
#include <functional>

#include "models.h"

class WebApiServer {
 public:
  explicit WebApiServer(AppState& state);
  void begin();
  void handleClient();
  void setOnConfigUpdated(std::function<void()> callback);

 private:
  void registerRoutes();
  void sendOptionsPreflight();
  void handleSetupPortalPage();
  void handleGetConfig();
  void handlePostConfig();
  void handleGetState();
  void handlePostTasks();
  void handlePostReset();
  void handlePostClearLogs();
  String serializeTaskJson(const PickTask& t) const;

  AppState& state_;
  WebServer server_;
  std::function<void()> onConfigUpdated_;
};
