#pragma once

#include <Arduino.h>
#include <vector>

#include "models.h"

namespace Storage {

bool init();

String jsonEscape(const String& raw);
String sanitizePipeField(const String& raw);

bool loadTasksOrSeedDemo(std::vector<PickTask>& tasks);
bool saveTasks(const std::vector<PickTask>& tasks);
bool parseAndSaveTasksPayload(const String& payload, std::vector<PickTask>& outTasks);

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
    bool offline);

String readEventsAsJsonArray();
bool clearEvents();

String readCloudQueueAsJsonArray();
bool clearCloudQueue();

bool loadMeta(int& unsyncedEvents, int& waveVersion);
bool saveMeta(int unsyncedEvents, int waveVersion);

bool loadCloudConfig(CloudConfig& outCfg);
bool saveCloudConfig(const CloudConfig& cfg);

}  // namespace Storage
