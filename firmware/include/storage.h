#pragma once

#include <Arduino.h>
#include <vector>

#include "models.h"

namespace Storage {

bool init();

String jsonEscape(const String& raw);
String sanitizePipeField(const String& raw);

// Offline LittleFS caches for Employee Login, Packing Bins, Order Queue & Active Tasks
bool loadEmployeesOrSeed(std::vector<EmployeeRecord>& employees);
bool parseAndSaveEmployeesPipe(const String& pipe, std::vector<EmployeeRecord>& out);

bool loadBinsOrSeed(std::vector<String>& bins);
bool parseAndSaveBinsPipe(const String& pipe, std::vector<String>& out);

bool loadOrdersOrSeed(std::vector<OrderSummary>& orders);
bool parseAndSaveOrdersPipe(const String& pipe, std::vector<OrderSummary>& out);

bool loadTasks(std::vector<PickTask>& tasks);
bool saveTasks(const std::vector<PickTask>& tasks);
bool parseAndSaveTasksPipe(const String& pipe, std::vector<PickTask>& outTasks);

// Append rich PharmaPick event to both /events.jsonl and /cloud_queue.jsonl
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
    bool offline);

String readEventsAsJsonArray();
bool clearEvents();

String readCloudQueueAsJsonArray(size_t& outLineCount);
bool trimCloudQueuePrefix(size_t dropCount, size_t& outRemainingCount);
bool clearCloudQueue();

bool loadMeta(int& unsyncedEvents, int& waveVersion);
bool saveMeta(int unsyncedEvents, int waveVersion);

bool loadCloudConfig(CloudConfig& outCfg);
bool saveCloudConfig(const CloudConfig& cfg);

}  // namespace Storage
