#include "storage.h"

#include <FS.h>
#include <LittleFS.h>

#include "config.h"

namespace Storage {

namespace {

bool parseTaskLine(const String& rawLine, size_t fallbackIndex, PickTask& outTask) {
  String line = rawLine;
  line.trim();
  if (line.isEmpty() || line.startsWith("#")) {
    return false;
  }

  String parts[7];
  int partIdx = 0;
  int start = 0;
  while (partIdx < 6) {
    int sep = line.indexOf('|', start);
    if (sep < 0) {
      break;
    }
    parts[partIdx++] = line.substring(start, sep);
    start = sep + 1;
  }
  parts[partIdx++] = line.substring(start);

  if (partIdx < 4) {
    return false;
  }

  for (int i = 0; i < partIdx; ++i) {
    parts[i].trim();
  }

  outTask.id = parts[0].isEmpty() ? ("T-" + String(fallbackIndex + 101)) : parts[0];
  outTask.bin = parts[1].isEmpty() ? "UNASSIGNED" : parts[1];
  outTask.item = parts[2].isEmpty() ? "Unnamed Item" : parts[2];
  outTask.barcode = parts[3];
  outTask.qtyReq = (partIdx >= 5 && parts[4].toInt() > 0) ? parts[4].toInt() : 1;
  outTask.qtyPicked = (partIdx >= 6 && parts[5].toInt() >= 0) ? parts[5].toInt() : 0;
  outTask.status = (partIdx >= 7 && !parts[6].isEmpty()) ? parts[6] : "PENDING";

  if (outTask.qtyPicked > outTask.qtyReq) {
    outTask.qtyPicked = outTask.qtyReq;
  }
  return !outTask.barcode.isEmpty();
}

void seedDemoWave(std::vector<PickTask>& tasks) {
  tasks.clear();
  tasks.push_back({"T-101", "A-01-04", "M8 Hex Bolt Pack", "SKU-1001", 2, 0, "PENDING"});
  tasks.push_back({"T-102", "A-02-11", "24V Proximity Sensor", "SKU-2044", 1, 0, "PENDING"});
  tasks.push_back({"T-103", "B-04-02", "NEMA17 Stepper Cable", "SKU-3090", 3, 0, "PENDING"});
  tasks.push_back({"T-104", "C-01-09", "DIN Rail Terminal 10x", "SKU-4120", 2, 0, "PENDING"});
}

void trimJsonlFileIfOversized(const char* filePath) {
  if (!LittleFS.exists(filePath)) {
    return;
  }

  File f = LittleFS.open(filePath, FILE_READ);
  if (!f) {
    return;
  }

  std::vector<String> lines;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (!line.isEmpty()) {
      lines.push_back(line);
    }
  }
  f.close();

  if (lines.size() <= MAX_EVENTS_LOGGED) {
    return;
  }

  File out = LittleFS.open(filePath, FILE_WRITE);
  if (!out) {
    return;
  }
  size_t startIdx = lines.size() - MAX_EVENTS_LOGGED;
  for (size_t i = startIdx; i < lines.size(); ++i) {
    out.println(lines[i]);
  }
  out.close();
}

String readJsonlAsArray(const char* filePath) {
  if (!LittleFS.exists(filePath)) {
    return "[]";
  }

  File f = LittleFS.open(filePath, FILE_READ);
  if (!f) {
    return "[]";
  }

  String out = "[";
  bool first = true;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (line.startsWith("{") && line.endsWith("}")) {
      if (!first) {
        out += ',';
      }
      out += line;
      first = false;
    }
  }
  f.close();
  out += ']';
  return out;
}

String normalizeCloudUrl(String raw) {
  raw.trim();
  while (raw.endsWith("/")) {
    raw.remove(raw.length() - 1);
  }
  return raw;
}

}  // namespace

bool init() {
  if (!LittleFS.begin(true)) {
    Serial.println("[Storage] LittleFS mount failed!");
    return false;
  }
  Serial.printf("[Storage] LittleFS mounted (%u / %u bytes used)\n",
                static_cast<unsigned>(LittleFS.usedBytes()),
                static_cast<unsigned>(LittleFS.totalBytes()));
  return true;
}

String jsonEscape(const String& raw) {
  String out;
  out.reserve(raw.length() + 8);
  for (size_t i = 0; i < raw.length(); ++i) {
    char c = raw.charAt(i);
    switch (c) {
      case '"':  out += "\\\""; break;
      case '\\': out += "\\\\"; break;
      case '\b': out += "\\b";  break;
      case '\f': out += "\\f";  break;
      case '\n': out += "\\n";  break;
      case '\r': out += "\\r";  break;
      case '\t': out += "\\t";  break;
      default:
        if (static_cast<uint8_t>(c) < 0x20) {
          char buf[8];
          snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned char>(c));
          out += buf;
        } else {
          out += c;
        }
        break;
    }
  }
  return out;
}

String sanitizePipeField(const String& raw) {
  String out = raw;
  out.replace("|", "/");
  out.replace("\r", " ");
  out.replace("\n", " ");
  out.trim();
  return out;
}

bool loadTasksOrSeedDemo(std::vector<PickTask>& tasks) {
  tasks.clear();
  if (!LittleFS.exists(PATH_TASKS_FILE)) {
    Serial.println("[Storage] No /tasks.txt found — seeding 4-item default warehouse wave.");
    seedDemoWave(tasks);
    return saveTasks(tasks);
  }

  File f = LittleFS.open(PATH_TASKS_FILE, FILE_READ);
  if (!f) {
    return false;
  }

  while (f.available() && tasks.size() < MAX_TASKS) {
    String line = f.readStringUntil('\n');
    PickTask task;
    if (parseTaskLine(line, tasks.size(), task)) {
      tasks.push_back(task);
    }
  }
  f.close();
  Serial.printf("[Storage] Loaded %u tasks from %s\n",
                static_cast<unsigned>(tasks.size()), PATH_TASKS_FILE);
  return true;
}

bool saveTasks(const std::vector<PickTask>& tasks) {
  File f = LittleFS.open(PATH_TASKS_FILE, FILE_WRITE);
  if (!f) {
    Serial.println("[Storage] Failed to open /tasks.txt for writing");
    return false;
  }

  for (const auto& t : tasks) {
    f.print(sanitizePipeField(t.id));
    f.print('|');
    f.print(sanitizePipeField(t.bin));
    f.print('|');
    f.print(sanitizePipeField(t.item));
    f.print('|');
    f.print(sanitizePipeField(t.barcode));
    f.print('|');
    f.print(t.qtyReq);
    f.print('|');
    f.print(t.qtyPicked);
    f.print('|');
    f.println(sanitizePipeField(t.status));
  }
  f.close();
  return true;
}

bool parseAndSaveTasksPayload(const String& payload, std::vector<PickTask>& outTasks) {
  std::vector<PickTask> parsed;
  int start = 0;
  const int len = static_cast<int>(payload.length());

  while (start <= len && parsed.size() < MAX_TASKS) {
    int nl = payload.indexOf('\n', start);
    String line = (nl < 0) ? payload.substring(start) : payload.substring(start, nl);
    PickTask task;
    if (parseTaskLine(line, parsed.size(), task)) {
      parsed.push_back(task);
    }
    if (nl < 0) {
      break;
    }
    start = nl + 1;
  }

  outTasks = parsed;
  return saveTasks(outTasks);
}

bool appendEventJsonl(
    uint32_t seq,
    const String& type,
    const String& taskId,
    const String& bin,
    const String& item,
    const String& barcode,
    const String& detail,
    int64_t epochSec,
    uint32_t uptimeMs,
    bool offline) {
  String line;
  line.reserve(240);
  line += "{\"seq\":";
  line += String(seq);
  line += ",\"type\":\"";
  line += jsonEscape(type);
  line += "\",\"taskId\":\"";
  line += jsonEscape(taskId);
  line += "\",\"bin\":\"";
  line += jsonEscape(bin);
  line += "\",\"item\":\"";
  line += jsonEscape(item);
  line += "\",\"barcode\":\"";
  line += jsonEscape(barcode);
  line += "\",\"detail\":\"";
  line += jsonEscape(detail);
  char epochBuf[24];
  snprintf(epochBuf, sizeof(epochBuf), "%lld", static_cast<long long>(epochSec));
  line += "\",\"epochSec\":";
  line += epochBuf;
  line += ",\"uptimeMs\":";
  line += String(uptimeMs);
  line += ",\"offline\":";
  line += (offline ? "true" : "false");
  line += "}";

  File hist = LittleFS.open(PATH_EVENTS_FILE, FILE_APPEND);
  if (!hist) {
    Serial.println("[Storage] Failed to open /events.jsonl for append");
    return false;
  }
  hist.println(line);
  hist.close();
  trimJsonlFileIfOversized(PATH_EVENTS_FILE);

  File queue = LittleFS.open(PATH_CLOUD_QUEUE_FILE, FILE_APPEND);
  if (queue) {
    queue.println(line);
    queue.close();
    trimJsonlFileIfOversized(PATH_CLOUD_QUEUE_FILE);
  }
  return true;
}

String readEventsAsJsonArray() {
  return readJsonlAsArray(PATH_EVENTS_FILE);
}

bool clearEvents() {
  bool ok = true;
  if (LittleFS.exists(PATH_EVENTS_FILE)) {
    ok = LittleFS.remove(PATH_EVENTS_FILE);
  }
  clearCloudQueue();
  return ok;
}

String readCloudQueueAsJsonArray() {
  return readJsonlAsArray(PATH_CLOUD_QUEUE_FILE);
}

bool clearCloudQueue() {
  if (!LittleFS.exists(PATH_CLOUD_QUEUE_FILE)) {
    return true;
  }
  return LittleFS.remove(PATH_CLOUD_QUEUE_FILE);
}

bool loadMeta(int& unsyncedEvents, int& waveVersion) {
  unsyncedEvents = 0;
  waveVersion = 0;
  if (!LittleFS.exists(PATH_META_FILE)) {
    return true;
  }
  File f = LittleFS.open(PATH_META_FILE, FILE_READ);
  if (!f) {
    return false;
  }
  String line1 = f.readStringUntil('\n');
  String line2 = f.available() ? f.readStringUntil('\n') : "";
  f.close();

  line1.trim();
  line2.trim();
  unsyncedEvents = line1.toInt();
  if (unsyncedEvents < 0) unsyncedEvents = 0;
  waveVersion = line2.isEmpty() ? 0 : line2.toInt();
  if (waveVersion < 0) waveVersion = 0;
  return true;
}

bool saveMeta(int unsyncedEvents, int waveVersion) {
  File f = LittleFS.open(PATH_META_FILE, FILE_WRITE);
  if (!f) {
    return false;
  }
  f.println(unsyncedEvents < 0 ? 0 : unsyncedEvents);
  f.println(waveVersion < 0 ? 0 : waveVersion);
  f.close();
  return true;
}

bool loadCloudConfig(CloudConfig& outCfg) {
  outCfg.staSsid = STA_SSID;
  outCfg.staPass = STA_PASS;
  outCfg.cloudUrl = normalizeCloudUrl(DEFAULT_CLOUD_URL);
  outCfg.deviceKey = DEFAULT_DEVICE_KEY;

  if (!LittleFS.exists(PATH_CLOUD_CFG_FILE)) {
    return true;
  }

  File f = LittleFS.open(PATH_CLOUD_CFG_FILE, FILE_READ);
  if (!f) {
    return false;
  }

  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    int eq = line.indexOf('=');
    if (eq <= 0) continue;
    String key = line.substring(0, eq);
    String val = line.substring(eq + 1);
    key.trim();
    val.trim();

    if (key == "staSsid")        outCfg.staSsid = val;
    else if (key == "staPass")   outCfg.staPass = val;
    else if (key == "cloudUrl")  outCfg.cloudUrl = normalizeCloudUrl(val);
    else if (key == "deviceKey") outCfg.deviceKey = val;
  }
  f.close();
  return true;
}

bool saveCloudConfig(const CloudConfig& cfg) {
  File f = LittleFS.open(PATH_CLOUD_CFG_FILE, FILE_WRITE);
  if (!f) {
    return false;
  }
  f.println("staSsid=" + cfg.staSsid);
  f.println("staPass=" + cfg.staPass);
  f.println("cloudUrl=" + normalizeCloudUrl(cfg.cloudUrl));
  f.println("deviceKey=" + cfg.deviceKey);
  f.close();
  return true;
}

}  // namespace Storage
