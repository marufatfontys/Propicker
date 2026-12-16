enum TaskStatus {
  pending('PENDING'),
  done('DONE'),
  empty('EMPTY');

  const TaskStatus(this.wireValue);
  final String wireValue;

  static TaskStatus fromWire(String? value) {
    switch (value?.toUpperCase().trim()) {
      case 'DONE':
      case 'PICKED':
        return TaskStatus.done;
      case 'EMPTY':
      case 'EMPTY_BIN':
        return TaskStatus.empty;
      default:
        return TaskStatus.pending;
    }
  }
}

enum ScanEventType {
  picked('PICKED'),
  emptyBin('EMPTY_BIN'),
  wrongScan('WRONG_SCAN');

  const ScanEventType(this.wireValue);
  final String wireValue;

  static ScanEventType fromWire(String? value) {
    switch (value?.toUpperCase().trim()) {
      case 'PICKED':
        return ScanEventType.picked;
      case 'EMPTY_BIN':
        return ScanEventType.emptyBin;
      default:
        return ScanEventType.wrongScan;
    }
  }
}

class PickTask {
  const PickTask({
    required this.id,
    required this.bin,
    required this.item,
    required this.barcode,
    required this.qtyReq,
    this.qtyPicked = 0,
    this.status = TaskStatus.pending,
  });

  final String id;
  final String bin;
  final String item;
  final String barcode;
  final int qtyReq;
  final int qtyPicked;
  final TaskStatus status;

  double get progress {
    if (qtyReq <= 0) return 0;
    return (qtyPicked / qtyReq).clamp(0.0, 1.0);
  }

  PickTask copyWith({
    String? id,
    String? bin,
    String? item,
    String? barcode,
    int? qtyReq,
    int? qtyPicked,
    TaskStatus? status,
  }) {
    return PickTask(
      id: id ?? this.id,
      bin: bin ?? this.bin,
      item: item ?? this.item,
      barcode: barcode ?? this.barcode,
      qtyReq: qtyReq ?? this.qtyReq,
      qtyPicked: qtyPicked ?? this.qtyPicked,
      status: status ?? this.status,
    );
  }

  factory PickTask.fromJson(Map<String, dynamic> json) {
    final qtyReq = (json['qtyReq'] as num?)?.toInt() ?? 1;
    final qtyPicked = (json['qtyPicked'] as num?)?.toInt() ?? 0;
    return PickTask(
      id: (json['id'] as String?) ?? '',
      bin: (json['bin'] as String?) ?? '-',
      item: (json['item'] as String?) ?? 'Unnamed Item',
      barcode: (json['barcode'] as String?) ?? '',
      qtyReq: qtyReq < 1 ? 1 : qtyReq,
      qtyPicked: qtyPicked < 0 ? 0 : qtyPicked,
      status: TaskStatus.fromWire(json['status'] as String?),
    );
  }

  static String _sanitizeField(String raw) {
    return raw
        .replaceAll('|', '/')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ')
        .trim();
  }

  /// Serializes into ESP32 `/tasks.txt` pipe-delimited format:
  /// `id|bin|item|barcode|qtyReq|qtyPicked|status`
  String toPipeLine() {
    return [
      _sanitizeField(id),
      _sanitizeField(bin),
      _sanitizeField(item),
      _sanitizeField(barcode),
      '$qtyReq',
      '$qtyPicked',
      status.wireValue,
    ].join('|');
  }

  static String toPipePayload(List<PickTask> tasks) {
    return tasks.map((t) => t.toPipeLine()).join('\n');
  }
}

class ScanEvent {
  const ScanEvent({
    required this.type,
    required this.taskId,
    required this.bin,
    required this.item,
    required this.barcode,
    required this.detail,
    required this.epochSec,
    required this.uptimeMs,
    required this.offline,
  });

  final ScanEventType type;
  final String taskId;
  final String bin;
  final String item;
  final String barcode;
  final String detail;
  final int epochSec;
  final int uptimeMs;
  final bool offline;

  factory ScanEvent.fromJson(Map<String, dynamic> json) {
    return ScanEvent(
      type: ScanEventType.fromWire(json['type'] as String?),
      taskId: (json['taskId'] as String?) ?? '',
      bin: (json['bin'] as String?) ?? '-',
      item: (json['item'] as String?) ?? '',
      barcode: (json['barcode'] as String?) ?? '',
      detail: (json['detail'] as String?) ?? '',
      epochSec: (json['epochSec'] as num?)?.toInt() ?? 0,
      uptimeMs: (json['uptimeMs'] as num?)?.toInt() ?? 0,
      offline: (json['offline'] as bool?) ?? false,
    );
  }

  String get formattedTimestamp {
    if (epochSec > 1700000000) {
      final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      final ss = dt.second.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    final totalSec = uptimeMs ~/ 1000;
    final mins = (totalSec ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    return '+$mins:$secs';
  }

  String get isoOrUptimeTimestamp {
    if (epochSec > 1700000000) {
      return DateTime.fromMillisecondsSinceEpoch(epochSec * 1000)
          .toIso8601String();
    }
    return '+${(uptimeMs / 1000).toStringAsFixed(1)}s';
  }
}

class ScannerState {
  const ScannerState({
    this.serverMode = 'direct',
    this.deviceConnected,
    this.deviceLastSeenSecAgo,
    this.waveVersion = 0,
    this.lastSyncBurstId = 0,
    this.currentTask,
    this.currentIndex = 0,
    this.lastScanned = '',
    this.unsyncedEvents = 0,
    this.syncedEventsCount = 0,
    this.uptimeMs = 0,
    this.apIp = '192.168.4.1',
    this.staIp = '',
    this.tasks = const [],
    this.events = const [],
  });

  final String serverMode;
  final bool? deviceConnected;
  final int? deviceLastSeenSecAgo;
  final int waveVersion;
  final int lastSyncBurstId;
  final PickTask? currentTask;
  final int currentIndex;
  final String lastScanned;
  final int unsyncedEvents;
  final int syncedEventsCount;
  final int uptimeMs;
  final String apIp;
  final String staIp;
  final List<PickTask> tasks;
  final List<ScanEvent> events;

  bool get isCloudServer => serverMode == 'cloud';

  factory ScannerState.fromJson(Map<String, dynamic> json) {
    final tasksJson = (json['tasks'] as List<dynamic>?) ?? const [];
    final eventsJson = (json['events'] as List<dynamic>?) ?? const [];
    final currentTaskJson = json['currentTask'] as Map<String, dynamic>?;

    return ScannerState(
      serverMode: (json['serverMode'] as String?) ?? 'direct',
      deviceConnected: json['deviceConnected'] as bool?,
      deviceLastSeenSecAgo: (json['deviceLastSeenSecAgo'] as num?)?.toInt(),
      waveVersion: (json['waveVersion'] as num?)?.toInt() ?? 0,
      lastSyncBurstId: (json['lastSyncBurstId'] as num?)?.toInt() ?? 0,
      currentTask:
          currentTaskJson != null ? PickTask.fromJson(currentTaskJson) : null,
      currentIndex: (json['currentIndex'] as num?)?.toInt() ?? 0,
      lastScanned: (json['lastScanned'] as String?) ?? '',
      unsyncedEvents: (json['unsyncedEvents'] as num?)?.toInt() ?? 0,
      syncedEventsCount: (json['syncedEventsCount'] as num?)?.toInt() ?? 0,
      uptimeMs: (json['uptimeMs'] as num?)?.toInt() ?? 0,
      apIp: (json['apIp'] as String?) ?? '192.168.4.1',
      staIp: (json['staIp'] as String?) ?? '',
      tasks: tasksJson
          .whereType<Map<String, dynamic>>()
          .map(PickTask.fromJson)
          .toList(),
      events: eventsJson
          .whereType<Map<String, dynamic>>()
          .map(ScanEvent.fromJson)
          .toList(),
    );
  }

  int get totalRequiredQty =>
      tasks.fold(0, (sum, task) => sum + task.qtyReq);

  int get totalPickedQty =>
      tasks.fold(0, (sum, task) => sum + task.qtyPicked);

  double get waveProgress {
    final total = totalRequiredQty;
    if (total <= 0) return 0;
    return (totalPickedQty / total).clamp(0.0, 1.0);
  }

  int get completedTasksCount =>
      tasks.where((t) => t.status == TaskStatus.done).length;

  int get emptyBinsCount =>
      tasks.where((t) => t.status == TaskStatus.empty).length;

  int get wrongScansCount =>
      events.where((e) => e.type == ScanEventType.wrongScan).length;
}

List<PickTask> createDemoPickWave() {
  return const [
    PickTask(
      id: 'T-101',
      bin: 'A-01-04',
      item: 'M8 Hex Bolt Pack',
      barcode: 'SKU-1001',
      qtyReq: 2,
    ),
    PickTask(
      id: 'T-102',
      bin: 'A-02-11',
      item: '24V Proximity Sensor',
      barcode: 'SKU-2044',
      qtyReq: 1,
    ),
    PickTask(
      id: 'T-103',
      bin: 'B-04-02',
      item: 'NEMA17 Stepper Cable',
      barcode: 'SKU-3090',
      qtyReq: 3,
    ),
    PickTask(
      id: 'T-104',
      bin: 'C-01-09',
      item: 'DIN Rail Terminal 10x',
      barcode: 'SKU-4120',
      qtyReq: 2,
    ),
    PickTask(
      id: 'T-105',
      bin: 'D-03-05',
      item: 'Pneumatic Push Fitting',
      barcode: 'SKU-5508',
      qtyReq: 2,
    ),
  ];
}

String _csvEscape(String value) {
  final needsQuotes = value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  if (!needsQuotes) return value;
  return '"${value.replaceAll('"', '""')}"';
}

String buildAuditLogCsv(List<ScanEvent> events) {
  final buffer = StringBuffer();
  buffer.writeln(
    'Timestamp,Status,Task ID,Bin,Item,Barcode,Detail,Cached In Dead Zone,Uptime (ms)',
  );
  for (final event in events) {
    final row = [
      event.isoOrUptimeTimestamp,
      event.type.wireValue,
      event.taskId,
      event.bin,
      event.item,
      event.barcode,
      event.detail,
      event.offline ? 'YES' : 'NO',
      '${event.uptimeMs}',
    ].map(_csvEscape).join(',');
    buffer.writeln(row);
  }
  return buffer.toString();
}
