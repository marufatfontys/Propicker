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

bool extractJsonString(const String& json, const char* key, String& out) {
  int pos = findJsonKeyValueStart(json, key);
  if (pos < 0 || pos >= static_cast<int>(json.length()) || json.charAt(pos) != '"') {
    return false;
  }
  pos++;
  out = "";
  const int len = static_cast<int>(json.length());
  while (pos < len) {
    char c = json.charAt(pos++);
    if (c == '"') return true;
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

void splitCsvIntoVector(const String& csv, std::vector<String>& out) {
  out.clear();
  if (csv.isEmpty()) return;
  int start = 0;
  const int len = static_cast<int>(csv.length());
  while (start <= len) {
    int comma = csv.indexOf(',', start);
    String item = (comma < 0) ? csv.substring(start) : csv.substring(start, comma);
    item.trim();
    if (!item.isEmpty()) out.push_back(item);
    if (comma < 0) break;
    start = comma + 1;
  }
}

}  // namespace

CloudSyncClient::CloudSyncClient(AppState& state) : state_(state) {}

void CloudSyncClient::begin() {
  WiFi.setAutoReconnect(true);
  reconnectSta();
}

void CloudSyncClient::reconnectSta() {
  if (state_.cloud.staSsid.isEmpty()) return;
  Serial.printf("[CloudSync] Connecting Wi-Fi STA to '%s'...\n", state_.cloud.staSsid.c_str());
  WiFi.disconnect(false, false);
  WiFi.begin(state_.cloud.staSsid.c_str(), state_.cloud.staPass.c_str());
  lastStaReconnectMs_ = millis();
}

void CloudSyncClient::loop(uint32_t nowMs) {
  if (!state_.cloud.hasCloudUrl() || state_.cloud.staSsid.isEmpty()) return;

  if (WiFi.status() != WL_CONNECTED) {
    if ((nowMs - lastStaReconnectMs_) >= 15000UL) {
      reconnectSta();
    }
    return;
  }

  bool due = state_.immediateCloudSyncRequested ||
             (nowMs - lastAttemptMs_) >= CLOUD_SYNC_INTERVAL_MS;
  if (!due) return;

  state_.immediateCloudSyncRequested = false;
  lastAttemptMs_ = nowMs;
  performSync(nowMs);
}

String CloudSyncClient::buildSyncPayload(uint32_t nowMs) const {
  String json;
  json.reserve(1024);
  json += "{\"bootId\":\"";
  json += Storage::jsonEscape(state_.bootId);
  json += "\",\"activePicker\":\"";
  json += Storage::jsonEscape(state_.activePicker);
  json += "\",\"activeMode\":\"";
  json += Storage::jsonEscape(state_.activeMode);
  json += "\",\"activeOrderId\":";
  json += String(state_.activeOrderId);
  json += ",\"lastScanned\":\"";
  json += Storage::jsonEscape(state_.lastScanned);
  json += "\",\"uptimeMs\":";
  json += String(nowMs);
  json += ",\"apIp\":\"";
  json += WiFi.softAPIP().toString();
  json += "\",\"staIp\":\"";
  json += WiFi.localIP().toString();
  json += "\",\"newEvents\":";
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
    secureClient.setInsecure();
    began = http.begin(secureClient, endpoint);
  } else {
    began = http.begin(plainClient, endpoint);
  }

  if (!began) return false;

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

  Serial.printf("[CloudSync] Sync HTTP %d -> caching locally in LittleFS\n", statusCode);
  http.end();
  return false;
}

bool CloudSyncClient::parseSyncResponse(const String& resp, uint32_t nowMs) {
  const bool wasSynced = state_.isSynced(nowMs);

  int64_t serverEpoch = extractJsonInt64(resp, "serverEpochSec", 0);
  state_.syncClock(serverEpoch, nowMs);

  String todayStr;
  if (extractJsonString(resp, "todayIso", todayStr) && todayStr.length() >= 10) {
    state_.todayIso = todayStr.substring(0, 10);
  }

  Storage::clearCloudQueue();
  state_.lastPollMs = nowMs;
  state_.hasEverSynced = true;
  if (state_.unsyncedEvents != 0) {
    state_.unsyncedEvents = 0;
    state_.uiDirty = true;
  }

  String empPipe;
  if (extractJsonString(resp, "employeesPipe", empPipe) && !empPipe.isEmpty()) {
    Storage::parseAndSaveEmployeesPipe(empPipe, state_.employees);
  }

  String binsPipe;
  if (extractJsonString(resp, "binsPipe", binsPipe) && !binsPipe.isEmpty()) {
    Storage::parseAndSaveBinsPipe(binsPipe, state_.validBins);
  }

  String ordersPipe;
  if (extractJsonString(resp, "ordersPipe", ordersPipe)) {
    static String lastOrdersPipe;
    if (ordersPipe != lastOrdersPipe) {
      lastOrdersPipe = ordersPipe;
      Storage::parseAndSaveOrdersPipe(ordersPipe, state_.orders);
      state_.uiDirty = true;
    }
  }

  int respOrderId = static_cast<int>(extractJsonInt64(resp, "activeOrderId", 0));
  if (respOrderId > 0 && respOrderId == state_.activeOrderId) {
    String orderBins;
    if (extractJsonString(resp, "activeOrderBins", orderBins) && !orderBins.isEmpty()) {
      state_.activeOrderBinsCsv = orderBins;
    }

    String serialsCsv;
    if (extractJsonString(resp, "activePickedSerials", serialsCsv)) {
      splitCsvIntoVector(serialsCsv, state_.pickedSerials);
    }

    String tasksPipe;
    if (extractJsonString(resp, "activeTasksPipe", tasksPipe) && !tasksPipe.isEmpty()) {
      static String lastTasksPipe;
      static int lastTasksOrderId = 0;
      if (tasksPipe != lastTasksPipe || respOrderId != lastTasksOrderId || !state_.tasksLoadedForOrder) {
        lastTasksPipe = tasksPipe;
        lastTasksOrderId = respOrderId;

        int prevTaskId = state_.currentTask() ? state_.currentTask()->taskId : 0;
        PickStage prevStage = state_.pickStage;

        Storage::parseAndSaveTasksPipe(tasksPipe, state_.tasks);
        state_.tasksLoadedForOrder = true;

        // Preserve current task & Location/Unit stage if still pending
        bool restored = false;
        for (size_t i = 0; i < state_.tasks.size(); ++i) {
          if (state_.tasks[i].taskId == prevTaskId && state_.tasks[i].status == "pending") {
            state_.currentTaskIndex = static_cast<int>(i);
            state_.pickStage = prevStage;
            restored = true;
            break;
          }
        }
        if (!restored) {
          state_.selectNextPendingTask();
        }
        state_.uiDirty = true;
      }
    }
  }

  int serverWaveVersion = static_cast<int>(extractJsonInt64(resp, "waveVersion", state_.waveVersion));
  state_.waveVersion = serverWaveVersion;
  Storage::saveMeta(state_.unsyncedEvents, state_.waveVersion);

  if (!wasSynced) {
    state_.uiDirty = true;
    Serial.println("[CloudSync] Synced with PharmaPick EduCloud!");
  }
  return true;
}
