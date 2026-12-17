#include "web_api.h"

#include <WiFi.h>
#include <esp_wifi.h>

#include "config.h"
#include "storage.h"

namespace {

String htmlEscape(const String& raw) {
  String out;
  out.reserve(raw.length() + 8);
  for (size_t i = 0; i < raw.length(); ++i) {
    char c = raw.charAt(i);
    if (c == '&') out += "&amp;";
    else if (c == '<') out += "&lt;";
    else if (c == '>') out += "&gt;";
    else if (c == '"') out += "&quot;";
    else out += c;
  }
  return out;
}

}  // namespace

WebApiServer::WebApiServer(AppState& state) : state_(state), server_(80) {}

void WebApiServer::setOnConfigUpdated(std::function<void()> callback) {
  onConfigUpdated_ = std::move(callback);
}

void WebApiServer::begin() {
  WiFi.persistent(false);
  WiFi.mode(WIFI_AP_STA);
  delay(100);
  WiFi.setSleep(false);

  wifi_country_t country = {"NL", 1, 13, 20, WIFI_COUNTRY_POLICY_MANUAL};
  esp_err_t cErr = esp_wifi_set_country(&country);

  bool apOk = WiFi.softAP(AP_SSID, AP_PASS, 6, 0, 4);
  delay(100);

  wifi_config_t apCfg;
  memset(&apCfg, 0, sizeof(apCfg));
  esp_wifi_get_config(WIFI_IF_AP, &apCfg);
  apCfg.ap.channel = 6;
  apCfg.ap.ssid_hidden = 0;
  apCfg.ap.max_connection = 4;
  apCfg.ap.beacon_interval = 100;
  apCfg.ap.dtim_period = 1;
  apCfg.ap.csa_count = 3;
  apCfg.ap.authmode = WIFI_AUTH_WPA2_PSK;
  apCfg.ap.pairwise_cipher = WIFI_CIPHER_TYPE_CCMP;
  apCfg.ap.pmf_cfg.capable = true;
  apCfg.ap.pmf_cfg.required = false;
  esp_err_t stopErr = esp_wifi_stop();
  esp_err_t cfgErr  = esp_wifi_set_config(WIFI_IF_AP, &apCfg);
  esp_err_t startErr = esp_wifi_start();
  delay(150);
  WiFi.setTxPower(WIFI_POWER_13dBm);

  IPAddress apIp(192, 168, 4, 1);
  IPAddress gateway(192, 168, 4, 1);
  IPAddress subnet(255, 255, 255, 0);
  WiFi.softAPConfig(apIp, gateway, subnet);

  wifi_config_t verify;
  esp_wifi_get_config(WIFI_IF_AP, &verify);
  Serial.printf("[WiFi] SoftAP '%s' ok=%d country=%d stop=%d cfg=%d start=%d | ch=%u hidden=%u dtim=%u auth=%d | IP=%s | TX=%d\n",
                reinterpret_cast<const char*>(verify.ap.ssid), apOk ? 1 : 0,
                static_cast<int>(cErr), static_cast<int>(stopErr),
                static_cast<int>(cfgErr), static_cast<int>(startErr),
                verify.ap.channel, verify.ap.ssid_hidden, verify.ap.dtim_period,
                static_cast<int>(verify.ap.authmode),
                WiFi.softAPIP().toString().c_str(),
                static_cast<int>(WiFi.getTxPower()));

  server_.enableCORS(true);
  registerRoutes();
  server_.begin();
  Serial.println("[HTTP] SoftAP Setup Portal & REST API listening on http://192.168.4.1/");
}

void WebApiServer::handleClient() { server_.handleClient(); }

void WebApiServer::sendOptionsPreflight() {
  server_.sendHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  server_.sendHeader("Access-Control-Allow-Headers", "Content-Type, Accept");
  server_.sendHeader("Access-Control-Max-Age", "86400");
  server_.send(204);
}

void WebApiServer::registerRoutes() {
  server_.on("/", HTTP_GET, [this]() { handleSetupPortalPage(); });

  server_.on("/api/config", HTTP_GET, [this]() { handleGetConfig(); });
  server_.on("/api/config", HTTP_POST, [this]() { handlePostConfig(); });
  server_.on("/api/config", HTTP_OPTIONS, [this]() { sendOptionsPreflight(); });

  server_.on("/api/state", HTTP_GET, [this]() { handleGetState(); });
  server_.on("/api/state", HTTP_OPTIONS, [this]() { sendOptionsPreflight(); });

  server_.on("/api/tasks", HTTP_POST, [this]() { handlePostTasks(); });
  server_.on("/api/tasks", HTTP_OPTIONS, [this]() { sendOptionsPreflight(); });

  server_.on("/api/reset", HTTP_POST, [this]() { handlePostReset(); });
  server_.on("/api/reset", HTTP_OPTIONS, [this]() { sendOptionsPreflight(); });

  server_.on("/api/clear_logs", HTTP_POST, [this]() { handlePostClearLogs(); });
  server_.on("/api/clear_logs", HTTP_OPTIONS, [this]() { sendOptionsPreflight(); });

  server_.onNotFound([this]() {
    if (server_.method() == HTTP_OPTIONS) {
      sendOptionsPreflight();
      return;
    }
    server_.send(404, "application/json", "{\"error\":\"Not found\"}");
  });
}

void WebApiServer::handleSetupPortalPage() {
  const bool staUp = (WiFi.status() == WL_CONNECTED);
  const bool synced = state_.isSynced(millis());
  String staBadge = staUp ? ("Connected (" + WiFi.localIP().toString() + ")") : "Not Connected";
  String syncBadge = synced ? "SYNCED" : ("OFFLINE (" + String(state_.unsyncedEvents) + " cached)");

  String html;
  html.reserve(2800);
  html += F("<!DOCTYPE html><html><head><meta charset='utf-8'>"
            "<meta name='viewport' content='width=device-width,initial-scale=1'>"
            "<title>PharmaPick Wristband Setup</title><style>"
            "body{font-family:-apple-system,system-ui,sans-serif;background:#0F172A;color:#F8FAFC;margin:0;padding:20px}"
            ".card{max-width:480px;margin:0 auto;background:#1E293B;border:1px solid #334155;border-radius:14px;padding:20px}"
            "h1{margin:0 0 6px;font-size:20px;color:#38BDF8}p{margin:0 0 14px;font-size:13px;color:#94A3B8}"
            ".stat{background:#0F172A;border:1px solid #334155;border-radius:10px;padding:10px 12px;margin-bottom:16px;font-size:12px;line-height:1.6}"
            "label{display:block;font-size:12px;color:#94A3B8;margin:10px 0 4px}"
            "input{width:100%;box-sizing:border-box;padding:10px;border-radius:8px;border:1px solid #334155;background:#0F172A;color:#F8FAFC;font-size:14px}"
            "button{width:100%;margin-top:16px;padding:11px;border:none;border-radius:10px;background:#38BDF8;color:#0F172A;font-weight:700;font-size:14px;cursor:pointer}"
            "</style></head><body><div class='card'>"
            "<h1>PharmaPick Wristband Setup</h1>"
            "<p>Configure your 2.4 GHz Wi-Fi hotspot &amp; Fontys EduCloud Cloudflare Tunnel URL (saved in LittleFS).</p>"
            "<div class='stat'>");
  html += "<b>SoftAP:</b> " + String(AP_SSID) + " (" + WiFi.softAPIP().toString() + ")<br>";
  html += "<b>Wi-Fi STA:</b> " + htmlEscape(staBadge) + "<br>";
  html += "<b>Sync State:</b> " + htmlEscape(syncBadge) + " | Picker: " +
          htmlEscape(state_.activePicker.isEmpty() ? "Logged Out" : state_.activePicker) + "</div>";
  html += "<form method='POST' action='/api/config'>";
  html += "<label>2.4 GHz Wi-Fi / Hotspot SSID</label><input name='staSsid' placeholder='My Phone Hotspot' value='" + htmlEscape(state_.cloud.staSsid) + "'>";
  html += "<label>Wi-Fi Password</label><input type='password' name='staPass' placeholder='Leave blank to keep existing password'>";
  html += "<label>EduCloud / Cloudflare Tunnel URL</label><input name='cloudUrl' placeholder='https://xxxx.trycloudflare.com' value='" + htmlEscape(state_.cloud.cloudUrl) + "'>";
  html += "<label>Optional Device API Key (X-Device-Key)</label><input name='deviceKey' placeholder='Optional' value='" + htmlEscape(state_.cloud.deviceKey) + "'>";
  html += F("<button type='submit'>Save &amp; Reconnect</button></form></div></body></html>");

  server_.send(200, "text/html", html);
}

void WebApiServer::handleGetConfig() {
  String json = "{";
  json += "\"staSsid\":\"" + Storage::jsonEscape(state_.cloud.staSsid) + "\",";
  json += "\"cloudUrl\":\"" + Storage::jsonEscape(state_.cloud.cloudUrl) + "\",";
  json += "\"hasDeviceKey\":" + String(state_.cloud.deviceKey.isEmpty() ? "false" : "true") + ",";
  json += "\"staConnected\":" + String(WiFi.status() == WL_CONNECTED ? "true" : "false") + ",";
  json += "\"staIp\":\"" + (WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString() : String("")) + "\"";
  json += "}";
  server_.send(200, "application/json", json);
}

void WebApiServer::handlePostConfig() {
  if (server_.hasArg("staSsid")) {
    state_.cloud.staSsid = server_.arg("staSsid");
    state_.cloud.staSsid.trim();
  }
  if (server_.hasArg("staPass")) {
    String pass = server_.arg("staPass");
    if (!pass.isEmpty()) state_.cloud.staPass = pass;
  }
  if (server_.hasArg("cloudUrl")) {
    String url = server_.arg("cloudUrl");
    url.trim();
    while (url.endsWith("/")) url.remove(url.length() - 1);
    state_.cloud.cloudUrl = url;
  }
  if (server_.hasArg("deviceKey")) {
    state_.cloud.deviceKey = server_.arg("deviceKey");
    state_.cloud.deviceKey.trim();
  }

  Storage::saveCloudConfig(state_.cloud);
  state_.immediateCloudSyncRequested = true;
  state_.uiDirty = true;
  if (onConfigUpdated_) onConfigUpdated_();

  server_.sendHeader("Location", "/");
  server_.send(303, "text/plain", "Saved! Reconnecting...");
}

String WebApiServer::serializeTaskJson(const PickTask& t) const {
  String out;
  out.reserve(180);
  out += "{\"id\":"; out += String(t.taskId);
  out += ",\"bin\":\""; out += Storage::jsonEscape(t.location);
  out += "\",\"item\":\""; out += Storage::jsonEscape(t.name);
  out += "\",\"barcode\":\""; out += Storage::jsonEscape(t.sku);
  out += "\",\"gtin\":\""; out += Storage::jsonEscape(t.gtin);
  out += "\",\"qtyReq\":"; out += String(t.qtyReq);
  out += ",\"qtyPicked\":"; out += String(t.qtyPicked);
  out += ",\"status\":\""; out += Storage::jsonEscape(t.status);
  out += "\"}";
  return out;
}

void WebApiServer::handleGetState() {
  const uint32_t nowMs = millis();
  if (server_.hasArg("ts")) {
    state_.syncClock(strtoll(server_.arg("ts").c_str(), nullptr, 10), nowMs);
  }
  state_.lastPollMs = nowMs;
  state_.hasEverSynced = true;
  if (!state_.cloud.hasCloudUrl() && state_.unsyncedEvents != 0) {
    state_.unsyncedEvents = 0;
    Storage::saveMeta(0, state_.waveVersion);
    state_.uiDirty = true;
  }

  String json;
  json.reserve(2048);
  json += "{\"activePicker\":\""; json += Storage::jsonEscape(state_.activePicker);
  json += "\",\"activeMode\":\""; json += Storage::jsonEscape(state_.activeMode);
  json += "\",\"activeOrderNumber\":\""; json += Storage::jsonEscape(state_.activeOrderNumber);
  json += "\",\"lastScanned\":\""; json += Storage::jsonEscape(state_.lastScanned);
  json += "\",\"unsyncedEvents\":"; json += String(state_.unsyncedEvents);
  json += ",\"uptimeMs\":"; json += String(nowMs);
  json += ",\"apIp\":\""; json += WiFi.softAPIP().toString();
  json += "\",\"staIp\":\"";
  if (WiFi.status() == WL_CONNECTED) json += WiFi.localIP().toString();
  json += "\",\"tasks\":[";
  for (size_t i = 0; i < state_.tasks.size(); ++i) {
    if (i > 0) json += ',';
    json += serializeTaskJson(state_.tasks[i]);
  }
  json += "],\"events\":"; json += Storage::readEventsAsJsonArray();
  json += "}";

  server_.send(200, "application/json", json);
}

void WebApiServer::handlePostTasks() {
  String body = server_.arg("plain");
  std::vector<PickTask> updated;
  if (!Storage::parseAndSaveTasksPipe(body, updated)) {
    server_.send(500, "application/json", "{\"ok\":false}");
    return;
  }
  state_.tasks = updated;
  state_.tasksLoadedForOrder = true;
  state_.selectNextPendingTask();
  state_.uiDirty = true;
  server_.send(200, "application/json", "{\"ok\":true,\"count\":" + String(state_.tasks.size()) + "}");
}

void WebApiServer::handlePostReset() {
  for (auto& t : state_.tasks) {
    t.qtyPicked = 0;
    t.status = "pending";
  }
  state_.currentTaskIndex = 0;
  state_.pickStage = PickStage::Location;
  Storage::saveTasks(state_.tasks);
  state_.uiDirty = true;
  server_.send(200, "application/json", "{\"ok\":true}");
}

void WebApiServer::handlePostClearLogs() {
  Storage::clearEvents();
  state_.unsyncedEvents = 0;
  Storage::saveMeta(0, state_.waveVersion);
  state_.uiDirty = true;
  server_.send(200, "application/json", "{\"ok\":true}");
}
