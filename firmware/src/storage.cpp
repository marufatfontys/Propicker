#include "storage.h"

#include <FS.h>
#include <LittleFS.h>

#include "config.h"

namespace Storage {

namespace {

int splitPipe(const String& line, String* parts, int maxParts) {
  int count = 0;
  int start = 0;
  while (count < maxParts - 1) {
    int sep = line.indexOf('|', start);
    if (sep < 0) break;
    parts[count] = line.substring(start, sep);
    parts[count].trim();
    count++;
    start = sep + 1;
  }
  parts[count] = line.substring(start);
  parts[count].trim();
  return count + 1;
}

void writeRawFile(const char* path, const String& content) {
  File f = LittleFS.open(path, FILE_WRITE);
  if (!f) return;
  f.print(content);
  f.close();
}

String readRawFile(const char* path) {
  if (!LittleFS.exists(path)) return "";
  File f = LittleFS.open(path, FILE_READ);
  if (!f) return "";
  String out = f.readString();
  f.close();
  return out;
}

void trimJsonlFileIfOversized(const char* filePath) {
  if (!LittleFS.exists(filePath)) return;
  File f = LittleFS.open(filePath, FILE_READ);
  if (!f) return;
  std::vector<String> lines;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (!line.isEmpty()) lines.push_back(line);
  }
  f.close();
  if (lines.size() <= MAX_EVENTS_LOGGED) return;

  File out = LittleFS.open(filePath, FILE_WRITE);
  if (!out) return;
  for (size_t i = lines.size() - MAX_EVENTS_LOGGED; i < lines.size(); ++i) {
    out.println(lines[i]);
  }
  out.close();
}

String readJsonlAsArray(const char* filePath) {
  if (!LittleFS.exists(filePath)) return "[]";
  File f = LittleFS.open(filePath, FILE_READ);
  if (!f) return "[]";
  String out = "[";
  bool first = true;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (line.startsWith("{") && line.endsWith("}")) {
      if (!first) out += ',';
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
  while (raw.endsWith("/")) raw.remove(raw.length() - 1);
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

// ----------------------------------------------------------------------------
// Employees (/employees.txt: EMP-001|M. Chen)
// ----------------------------------------------------------------------------
bool parseAndSaveEmployeesPipe(const String& pipe, std::vector<EmployeeRecord>& out) {
  std::vector<EmployeeRecord> parsed;
  int start = 0;
  const int len = static_cast<int>(pipe.length());
  while (start <= len) {
    int nl = pipe.indexOf('\n', start);
    String line = (nl < 0) ? pipe.substring(start) : pipe.substring(start, nl);
    line.trim();
    if (!line.isEmpty()) {
      String parts[2];
      if (splitPipe(line, parts, 2) >= 2 && !parts[0].isEmpty()) {
        parsed.push_back({parts[0], parts[1]});
      }
    }
    if (nl < 0) break;
    start = nl + 1;
  }
  if (!parsed.empty()) {
    out = parsed;
    writeRawFile(PATH_EMPLOYEES_FILE, pipe);
    return true;
  }
  return false;
}

bool loadEmployeesOrSeed(std::vector<EmployeeRecord>& employees) {
  String raw = readRawFile(PATH_EMPLOYEES_FILE);
  if (!raw.isEmpty() && parseAndSaveEmployeesPipe(raw, employees)) {
    return true;
  }
  const String seed = "EMP-001|M. Chen\nEMP-002|A. Jansen\nEMP-003|S. Bakker\n";
  return parseAndSaveEmployeesPipe(seed, employees);
}

// ----------------------------------------------------------------------------
// Packing Bins (/bins.txt: PCK-BIN-001)
// ----------------------------------------------------------------------------
bool parseAndSaveBinsPipe(const String& pipe, std::vector<String>& out) {
  std::vector<String> parsed;
  int start = 0;
  const int len = static_cast<int>(pipe.length());
  while (start <= len) {
    int nl = pipe.indexOf('\n', start);
    String line = (nl < 0) ? pipe.substring(start) : pipe.substring(start, nl);
    line.trim();
    if (!line.isEmpty()) parsed.push_back(line);
    if (nl < 0) break;
    start = nl + 1;
  }
  if (!parsed.empty()) {
    out = parsed;
    writeRawFile(PATH_BINS_FILE, pipe);
    return true;
  }
  return false;
}

bool loadBinsOrSeed(std::vector<String>& bins) {
  String raw = readRawFile(PATH_BINS_FILE);
  if (!raw.isEmpty() && parseAndSaveBinsPipe(raw, bins)) {
    return true;
  }
  String seed;
  for (int i = 1; i <= 20; ++i) {
    char buf[16];
    snprintf(buf, sizeof(buf), "PCK-BIN-%03d\n", i);
    seed += buf;
  }
  return parseAndSaveBinsPipe(seed, bins);
}

// ----------------------------------------------------------------------------
// Order Queue (/orders.txt: id|orderNumber|group|category|mode|totalQty|pickedQty|binsCsv|pickingActive)
// ----------------------------------------------------------------------------
bool parseAndSaveOrdersPipe(const String& pipe, std::vector<OrderSummary>& out) {
  std::vector<OrderSummary> parsed;
  int start = 0;
  const int len = static_cast<int>(pipe.length());
  while (start <= len && parsed.size() < 40) {
    int nl = pipe.indexOf('\n', start);
    String line = (nl < 0) ? pipe.substring(start) : pipe.substring(start, nl);
    line.trim();
    if (!line.isEmpty()) {
      String parts[9];
      if (splitPipe(line, parts, 9) >= 7) {
        OrderSummary o;
        o.id = parts[0].toInt();
        o.orderNumber = parts[1];
        o.groupName = parts[2];
        o.category = parts[3];
        o.mode = parts[4];
        o.totalQty = parts[5].toInt();
        o.pickedQty = parts[6].toInt();
        o.binsCsv = parts[7];
        o.pickingActive = (parts[8] == "1");
        if (o.id > 0 && !o.orderNumber.isEmpty()) {
          parsed.push_back(o);
        }
      }
    }
    if (nl < 0) break;
    start = nl + 1;
  }
  out = parsed;
  writeRawFile(PATH_ORDERS_FILE, pipe);
  return true;
}

bool loadOrdersOrSeed(std::vector<OrderSummary>& orders) {
  String raw = readRawFile(PATH_ORDERS_FILE);
  if (!raw.isEmpty()) {
    return parseAndSaveOrdersPipe(raw, orders);
  }
  // Starter offline fallback until first EduCloud sync
  const String seed =
      "1|RX-1001|Group1|standard|ambient|4|0||0\n"
      "2|RX-1002|Group3|d2p|ambient|3|0||0\n"
      "3|RX-1003|Group2|standard|cool|3|0||0\n";
  return parseAndSaveOrdersPipe(seed, orders);
}

// ----------------------------------------------------------------------------
// Active Order Tasks (/tasks.txt: taskId|location|sku|gtin|name|qty|pickedQty|status|batch|expiry)
// ----------------------------------------------------------------------------
bool parseAndSaveTasksPipe(const String& pipe, std::vector<PickTask>& outTasks) {
  std::vector<PickTask> parsed;
  int start = 0;
  const int len = static_cast<int>(pipe.length());
  while (start <= len && parsed.size() < MAX_TASKS) {
    int nl = pipe.indexOf('\n', start);
    String line = (nl < 0) ? pipe.substring(start) : pipe.substring(start, nl);
    line.trim();
    if (!line.isEmpty()) {
      String parts[10];
      if (splitPipe(line, parts, 10) >= 8) {
        PickTask t;
        t.taskId = parts[0].toInt();
        t.location = parts[1];
        t.sku = parts[2];
        t.gtin = parts[3];
        t.name = parts[4];
        t.qtyReq = max(1, static_cast<int>(parts[5].toInt()));
        t.qtyPicked = max(0, static_cast<int>(parts[6].toInt()));
        t.status = parts[7].isEmpty() ? "pending" : parts[7];
        t.batchLot = parts[8];
        t.expiryDate = parts[9];
        if (!t.location.isEmpty()) {
          parsed.push_back(t);
        }
      }
    }
    if (nl < 0) break;
    start = nl + 1;
  }
  outTasks = parsed;
  return saveTasks(outTasks);
}

bool loadTasks(std::vector<PickTask>& tasks) {
  String raw = readRawFile(PATH_TASKS_FILE);
  if (raw.isEmpty()) {
    tasks.clear();
    return false;
  }
  return parseAndSaveTasksPipe(raw, tasks);
}

bool saveTasks(const std::vector<PickTask>& tasks) {
  File f = LittleFS.open(PATH_TASKS_FILE, FILE_WRITE);
  if (!f) return false;
  for (const auto& t : tasks) {
    f.print(t.taskId); f.print('|');
    f.print(sanitizePipeField(t.location)); f.print('|');
    f.print(sanitizePipeField(t.sku)); f.print('|');
    f.print(sanitizePipeField(t.gtin)); f.print('|');
    f.print(sanitizePipeField(t.name)); f.print('|');
    f.print(t.qtyReq); f.print('|');
    f.print(t.qtyPicked); f.print('|');
    f.print(sanitizePipeField(t.status)); f.print('|');
    f.print(sanitizePipeField(t.batchLot)); f.print('|');
    f.println(sanitizePipeField(t.expiryDate));
  }
  f.close();
  return true;
}

// ----------------------------------------------------------------------------
// Events & Offline Cloud Queue (/events.jsonl & /cloud_queue.jsonl)
// ----------------------------------------------------------------------------
bool appendEventJsonl(
    uint32_t seq,
    const String& type,
    int orderId,
    const String& orderNumber,
    int taskId,
    const String& bin,
    const String& item,
    const String& barcode,
    const String& detail,
    const String& picker,
    const String& gtin,
    const String& batch,
    const String& expiry,
    const String& serial,
    int64_t epochSec,
    uint32_t uptimeMs,
    bool offline) {
  char epochBuf[24];
  snprintf(epochBuf, sizeof(epochBuf), "%lld", static_cast<long long>(epochSec));

  String line;
  line.reserve(320);
  line += "{\"seq\":"; line += String(seq);
  line += ",\"type\":\""; line += jsonEscape(type);
  line += "\",\"orderId\":"; line += String(orderId);
  line += ",\"orderNumber\":\""; line += jsonEscape(orderNumber);
  line += "\",\"taskId\":"; line += String(taskId);
  line += ",\"bin\":\""; line += jsonEscape(bin);
  line += "\",\"item\":\""; line += jsonEscape(item);
  line += "\",\"barcode\":\""; line += jsonEscape(barcode);
  line += "\",\"detail\":\""; line += jsonEscape(detail);
  line += "\",\"picker\":\""; line += jsonEscape(picker);
  line += "\",\"gtin\":\""; line += jsonEscape(gtin);
  line += "\",\"batch\":\""; line += jsonEscape(batch);
  line += "\",\"expiry\":\""; line += jsonEscape(expiry);
  line += "\",\"serial\":\""; line += jsonEscape(serial);
  line += "\",\"epochSec\":"; line += epochBuf;
  line += ",\"uptimeMs\":"; line += String(uptimeMs);
  line += ",\"offline\":"; line += (offline ? "true" : "false");
  line += "}";

  File hist = LittleFS.open(PATH_EVENTS_FILE, FILE_APPEND);
  if (hist) {
    hist.println(line);
    hist.close();
    trimJsonlFileIfOversized(PATH_EVENTS_FILE);
  }

  File queue = LittleFS.open(PATH_CLOUD_QUEUE_FILE, FILE_APPEND);
  if (!queue) return false;
  queue.println(line);
  queue.close();
  trimJsonlFileIfOversized(PATH_CLOUD_QUEUE_FILE);
  return true;
}

String readEventsAsJsonArray() { return readJsonlAsArray(PATH_EVENTS_FILE); }

bool clearEvents() {
  bool ok = true;
  if (LittleFS.exists(PATH_EVENTS_FILE)) ok = LittleFS.remove(PATH_EVENTS_FILE);
  clearCloudQueue();
  return ok;
}

String readCloudQueueAsJsonArray(size_t& outLineCount) {
  outLineCount = 0;
  if (!LittleFS.exists(PATH_CLOUD_QUEUE_FILE)) return "[]";
  File f = LittleFS.open(PATH_CLOUD_QUEUE_FILE, FILE_READ);
  if (!f) return "[]";

  String out = "[";
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (line.isEmpty()) continue;
    if (outLineCount > 0) out += ',';
    out += line;
    outLineCount++;
  }
  f.close();
  out += ']';
  return out;
}

bool trimCloudQueuePrefix(size_t dropCount, size_t& outRemainingCount) {
  outRemainingCount = 0;
  if (!LittleFS.exists(PATH_CLOUD_QUEUE_FILE)) return true;

  File f = LittleFS.open(PATH_CLOUD_QUEUE_FILE, FILE_READ);
  if (!f) return false;

  std::vector<String> kept;
  size_t seen = 0;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    if (line.isEmpty()) continue;
    if (seen >= dropCount) {
      kept.push_back(line);
    }
    seen++;
  }
  f.close();

  outRemainingCount = kept.size();
  if (dropCount == 0) return true;

  if (kept.empty()) {
    return LittleFS.remove(PATH_CLOUD_QUEUE_FILE);
  }

  File w = LittleFS.open(PATH_CLOUD_QUEUE_FILE, FILE_WRITE);
  if (!w) return false;
  for (const auto& l : kept) {
    w.println(l);
  }
  w.close();
  return true;
}

bool clearCloudQueue() {
  if (!LittleFS.exists(PATH_CLOUD_QUEUE_FILE)) return true;
  return LittleFS.remove(PATH_CLOUD_QUEUE_FILE);
}

bool loadMeta(int& unsyncedEvents, int& waveVersion) {
  unsyncedEvents = 0;
  waveVersion = 0;
  if (!LittleFS.exists(PATH_META_FILE)) return true;
  File f = LittleFS.open(PATH_META_FILE, FILE_READ);
  if (!f) return false;
  String l1 = f.readStringUntil('\n');
  String l2 = f.available() ? f.readStringUntil('\n') : "";
  f.close();
  l1.trim(); l2.trim();
  unsyncedEvents = max(0, static_cast<int>(l1.toInt()));
  waveVersion = max(0, static_cast<int>(l2.toInt()));
  return true;
}

bool saveMeta(int unsyncedEvents, int waveVersion) {
  File f = LittleFS.open(PATH_META_FILE, FILE_WRITE);
  if (!f) return false;
  f.println(max(0, unsyncedEvents));
  f.println(max(0, waveVersion));
  f.close();
  return true;
}

bool loadCloudConfig(CloudConfig& outCfg) {
  outCfg.staSsid = STA_SSID;
  outCfg.staPass = STA_PASS;
  outCfg.cloudUrl = normalizeCloudUrl(DEFAULT_CLOUD_URL);
  outCfg.deviceKey = DEFAULT_DEVICE_KEY;
  if (!LittleFS.exists(PATH_CLOUD_CFG_FILE)) return true;

  File f = LittleFS.open(PATH_CLOUD_CFG_FILE, FILE_READ);
  if (!f) return false;
  while (f.available()) {
    String line = f.readStringUntil('\n');
    line.trim();
    int eq = line.indexOf('=');
    if (eq <= 0) continue;
    String k = line.substring(0, eq);
    String v = line.substring(eq + 1);
    k.trim(); v.trim();
    if (k == "staSsid") outCfg.staSsid = v;
    else if (k == "staPass") outCfg.staPass = v;
    else if (k == "cloudUrl") outCfg.cloudUrl = normalizeCloudUrl(v);
    else if (k == "deviceKey") outCfg.deviceKey = v;
  }
  f.close();
  return true;
}

bool saveCloudConfig(const CloudConfig& cfg) {
  File f = LittleFS.open(PATH_CLOUD_CFG_FILE, FILE_WRITE);
  if (!f) return false;
  f.println("staSsid=" + cfg.staSsid);
  f.println("staPass=" + cfg.staPass);
  f.println("cloudUrl=" + normalizeCloudUrl(cfg.cloudUrl));
  f.println("deviceKey=" + cfg.deviceKey);
  f.close();
  return true;
}

}  // namespace Storage
