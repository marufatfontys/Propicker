#include "cloud_sync.h"

#include <HTTPClient.h>
#include <WiFi.h>
#include <WiFiClient.h>
#include <WiFiClientSecure.h>

#include "config.h"
#include "storage.h"

namespace {

int findJsonKeyValueStart(const String& json, const char* key) {
  String needle = String("\"") + key + "\":";
  int pos = json.indexOf(needle);
  if (pos < 0) return -1;
  pos += static_cast<int>(needle.length());
  while (pos < static_cast<int>(json.length()) &&
         (json.charAt(pos) == ' ' || json.charAt(pos) == '\t')) {
    pos++;
  }
  return pos;
}

int64_t extractJsonInt64(const String& json, const char* key, int64_t fallback) {
  int pos = findJsonKeyValueStart(json, key);
  if (pos < 0) return fallback;
  return strtoll(json.c_str() + pos, nullptr, 10);
}

bool extractJsonBool(const String& json, const char* key, bool fallback) {
  int pos = findJsonKeyValueStart(json, key);
  if (pos < 0) return fallback;
  if (json.startsWith("true", pos)) return true;
  if (json.startsWith("false", pos)) return false;
  return fallback;
}

bool extractJsonString(const String& json, const char* key, String& out) {
  int pos = findJsonKeyValueStart(json, key);
  if (pos < 0 || pos >= static_cast<int>(json.length()) || json.charAt(pos) != '"') {
    return false;
  }
  pos++;  // skip opening quote
  out = "";
  const int len = static_cast<int>(json.length());
  while (pos < len) {
    char c = json.charAt(pos++);
    if (c == '"') {
      return true;
    }
    if (c == '\\' && pos < len) {
      char esc = json.charAt(pos++);
      switch (esc) {
        case 'n':  out += '\n'; break;
        case 'r':  out += '\r'; break;
        case 't':  out += '\t'; break;
        case '"':  out += '"';  break;
        case '\\': out += '\\'; break;
        case '/':  out += '/';  break;
        default:   out += esc;  break;
      }
    } else {
      out += c;
    }
  }
  return false;
}

}  // namespace

CloudSyncClient::CloudSyncClient(AppState& state) : state_(state) {}

void CloudSyncClient::begin() {
  WiFi.setAutoReconnect(true);
  reconnectSta();
}

void CloudSyncClient::reconnectSta() {
  if (state_.cloud.staSsid.isEmpty()) {
    return;
  }
  Serial.printf("[CloudSync] Connecting Wi-Fi STA to '%s'...\n",
                state_.cloud.staSsid.c_str());
  WiFi.disconnect(false, false);
  WiFi.begin(state_.cloud.staSsid.c_str(), state_.cloud.staPass.c_str());
  lastStaReconnectMs_ = millis();
}

void CloudSyncClient::loop(uint32_t nowMs) {
  if (!state_.cloud.hasCloudUrl() || state_.cloud.staSsid.isEmpty()) {
    return;
  }

  if (WiFi.status() != WL_CONNECTED) {
    if ((nowMs - lastStaReconnectMs_) >= 15000UL) {
      reconnectSta();
    }
    return;
  }

  bool due = state_.immediateCloudSyncRequested ||
             (nowMs - lastAttemptMs_) >= CLOUD_SYNC_INTERVAL_MS;
  if (!due) {
    return;
  }

  state_.immediateCloudSyncRequested = false;
  lastAttemptMs_ = nowMs;
  performSync(nowMs);
}

String CloudSyncClient::buildSyncPayload(uint32_t nowMs) const {
  String json;
  json.reserve(1024);
  json += "{\"bootId\":\"";
  json += Storage::jsonEscape(state_.bootId);
  json += "\",\"waveVersion\":";
  json += String(state_.waveVersion);
  json += ",\"currentIndex\":";
  json += String(state_.currentIndex);
  json += ",\"lastScanned\":\"";
  json += Storage::jsonEscape(state_.lastScanned);
  json += "\",\"uptimeMs\":";
  json += String(nowMs);
  json += ",\"apIp\":\"";
  json += WiFi.softAPIP().toString();
  json += "\",\"staIp\":\"";
  json += WiFi.localIP().toString();
  json += "\",\"tasks\":[";
  for (size_t i = 0; i < state_.tasks.size(); ++i) {
    if (i > 0) json += ',';
    json += "{\"id\":\"";
    json += Storage::jsonEscape(state_.tasks[i].id);
    json += "\",\"qtyPicked\":";
    json += String(state_.tasks[i].qtyPicked);
    json += ",\"status\":\"";
    json += Storage::jsonEscape(state_.tasks[i].status);
    json += "\"}";
  }
  json += "],\"newEvents\":";
  json += Storage::readCloudQueueAsJsonArray();
  json += "}";
  return json;
}

bool CloudSyncClient::performSync(uint32_t nowMs) {
  String endpoint = state_.cloud.cloudUrl + "/api/device/sync";
  String body = buildSyncPayload(nowMs);

  HTTPClient http;
  http.setTimeout(CLOUD_HTTP_TIMEOUT_MS);
  http.setConnectTimeout(CLOUD_HTTP_TIMEOUT_MS);

  bool began = false;
  WiFiClient plainClient;
  WiFiClientSecure secureClient;

  if (endpoint.startsWith("https://")) {
    secureClient.setInsecure();  // Cloudflare Universal SSL / rotating edge certs
    began = http.begin(secureClient, endpoint);
  } else {
    began = http.begin(plainClient, endpoint);
  }

  if (!began) {
    Serial.printf("[CloudSync] HTTPClient begin failed for %s\n", endpoint.c_str());
    return false;
  }

  http.addHeader("Content-Type", "application/json");
  if (!state_.cloud.deviceKey.isEmpty()) {
    http.addHeader("X-Device-Key", state_.cloud.deviceKey);
  }

  int statusCode = http.POST(body);
  if (statusCode == 200) {
    String resp = http.getString();
    http.end();
    return parseSyncResponse(resp, millis());
  }

  Serial.printf("[CloudSync] Sync failed (HTTP %d) -> staying offline in LittleFS\n", statusCode);
  http.end();
  return false;
}

bool CloudSyncClient::parseSyncResponse(const String& resp, uint32_t nowMs) {
  const bool wasSynced = state_.isSynced(nowMs);

  int64_t serverEpoch = extractJsonInt64(resp, "serverEpochSec", 0);
  state_.syncClock(serverEpoch, nowMs);

  int serverWaveVersion = static_cast<int>(extractJsonInt64(resp, "waveVersion", state_.waveVersion));
  bool shouldUpdateTasks = extractJsonBool(resp, "updateTasks", false);

  Storage::clearCloudQueue();
  state_.lastPollMs = nowMs;
  state_.hasEverSynced = true;
  if (state_.unsyncedEvents != 0) {
    state_.unsyncedEvents = 0;
    state_.uiDirty = true;
  }

  if (shouldUpdateTasks) {
    String tasksPipe;
    if (extractJsonString(resp, "tasksPipe", tasksPipe)) {
      std::vector<PickTask> updated;
      if (Storage::parseAndSaveTasksPayload(tasksPipe, updated)) {
        state_.tasks = updated;
        state_.selectFirstPendingOrZero();
        state_.uiDirty = true;
        Serial.printf("[CloudSync] Pulled updated wave v%d (%u tasks) from EduCloud\n",
                      serverWaveVersion, static_cast<unsigned>(state_.tasks.size()));
      }
    }
  }

  if (serverWaveVersion != state_.waveVersion || state_.unsyncedEvents == 0) {
    state_.waveVersion = serverWaveVersion;
    Storage::saveMeta(state_.unsyncedEvents, state_.waveVersion);
  }

  if (!wasSynced) {
    state_.uiDirty = true;
    Serial.println("[CloudSync] Connected & synced with EduCloud server!");
  }
  return true;
}
