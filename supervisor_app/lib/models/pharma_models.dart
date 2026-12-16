class DeviceStatus {
  const DeviceStatus({
    this.connected = false,
    this.lastSeenSecAgo,
    this.activePicker = '',
    this.activeMode = '',
    this.activeOrderId = 0,
    this.activeOrderNumber = '',
    this.lastScanned = '',
    this.apIp = '192.168.4.1',
    this.staIp = '',
    this.uptimeMs = 0,
    this.syncedEventsCount = 0,
    this.lastSyncBurstId = 0,
  });

  final bool connected;
  final int? lastSeenSecAgo;
  final String activePicker;
  final String activeMode;
  final int activeOrderId;
  final String activeOrderNumber;
  final String lastScanned;
  final String apIp;
  final String staIp;
  final int uptimeMs;
  final int syncedEventsCount;
  final int lastSyncBurstId;

  factory DeviceStatus.fromJson(Map<String, dynamic> json) {
    return DeviceStatus(
      connected: (json['connected'] as bool?) ?? false,
      lastSeenSecAgo: (json['lastSeenSecAgo'] as num?)?.toInt(),
      activePicker: (json['activePicker'] as String?) ?? '',
      activeMode: (json['activeMode'] as String?) ?? '',
      activeOrderId: (json['activeOrderId'] as num?)?.toInt() ?? 0,
      activeOrderNumber: (json['activeOrderNumber'] as String?) ?? '',
      lastScanned: (json['lastScanned'] as String?) ?? '',
      apIp: (json['apIp'] as String?) ?? '192.168.4.1',
      staIp: (json['staIp'] as String?) ?? '',
      uptimeMs: (json['uptimeMs'] as num?)?.toInt() ?? 0,
      syncedEventsCount: (json['syncedEventsCount'] as num?)?.toInt() ?? 0,
      lastSyncBurstId: (json['lastSyncBurstId'] as num?)?.toInt() ?? 0,
    );
  }
}

class MonitorKpis {
  const MonitorKpis({
    this.openOrders = 0,
    this.ongoingOrders = 0,
    this.completedOrders = 0,
    this.unitsPickedToday = 0,
    this.avgUnitsPerHour = 0,
    this.currentHourUnits = 0,
    this.lowStockCount = 0,
    this.emptyBinsFlagged = 0,
  });

  final int openOrders;
  final int ongoingOrders;
  final int completedOrders;
  final int unitsPickedToday;
  final int avgUnitsPerHour;
  final int currentHourUnits;
  final int lowStockCount;
  final int emptyBinsFlagged;

  factory MonitorKpis.fromJson(Map<String, dynamic> json) {
    return MonitorKpis(
      openOrders: (json['openOrders'] as num?)?.toInt() ?? 0,
      ongoingOrders: (json['ongoingOrders'] as num?)?.toInt() ?? 0,
      completedOrders: (json['completedOrders'] as num?)?.toInt() ?? 0,
      unitsPickedToday: (json['unitsPickedToday'] as num?)?.toInt() ?? 0,
      avgUnitsPerHour: (json['avgUnitsPerHour'] as num?)?.toInt() ?? 0,
      currentHourUnits: (json['currentHourUnits'] as num?)?.toInt() ?? 0,
      lowStockCount: (json['lowStockCount'] as num?)?.toInt() ?? 0,
      emptyBinsFlagged: (json['emptyBinsFlagged'] as num?)?.toInt() ?? 0,
    );
  }
}

class OrderRow {
  const OrderRow({
    required this.id,
    required this.orderNumber,
    required this.groupName,
    required this.category,
    required this.mode,
    required this.status,
    this.pickBin,
    this.bins = const [],
    this.pickingActive = false,
    this.activePicker = '',
    this.cooldownRemainingSec = 0,
    this.createdAtMs = 0,
    this.itemCount = 0,
    this.pickedLines = 0,
    this.totalQty = 0,
    this.pickedQty = 0,
  });

  final int id;
  final String orderNumber;
  final String groupName;
  final String category;
  final String mode;
  final String status;
  final String? pickBin;
  final List<String> bins;
  final bool pickingActive;
  final String activePicker;
  final int cooldownRemainingSec;
  final int createdAtMs;
  final int itemCount;
  final int pickedLines;
  final int totalQty;
  final int pickedQty;

  double get progress =>
      totalQty > 0 ? (pickedQty / totalQty).clamp(0.0, 1.0) : 0.0;

  factory OrderRow.fromJson(Map<String, dynamic> json) {
    return OrderRow(
      id: (json['id'] as num?)?.toInt() ?? 0,
      orderNumber: (json['orderNumber'] as String?) ?? '',
      groupName: (json['groupName'] as String?) ?? 'Group1',
      category: (json['category'] as String?) ?? 'standard',
      mode: (json['mode'] as String?) ?? 'ambient',
      status: (json['status'] as String?) ?? 'open',
      pickBin: json['pickBin'] as String?,
      bins: ((json['bins'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      pickingActive: (json['pickingActive'] as bool?) ?? false,
      activePicker: (json['activePicker'] as String?) ?? '',
      cooldownRemainingSec:
          (json['cooldownRemainingSec'] as num?)?.toInt() ?? 0,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      pickedLines: (json['pickedLines'] as num?)?.toInt() ?? 0,
      totalQty: (json['totalQty'] as num?)?.toInt() ?? 0,
      pickedQty: (json['pickedQty'] as num?)?.toInt() ?? 0,
    );
  }
}

class PickedPack {
  const PickedPack({
    required this.serial,
    required this.batch,
    required this.expiry,
    required this.gtin,
  });

  final String serial;
  final String batch;
  final String expiry;
  final String gtin;

  factory PickedPack.fromJson(Map<String, dynamic> json) {
    return PickedPack(
      serial: (json['serial'] as String?) ?? '',
      batch: (json['batch'] as String?) ?? '',
      expiry: (json['expiry'] as String?) ?? '',
      gtin: (json['gtin'] as String?) ?? '',
    );
  }
}

class CompletedOrderRow {
  const CompletedOrderRow({
    required this.id,
    required this.orderNumber,
    required this.groupName,
    required this.category,
    required this.mode,
    this.pickBin,
    this.bins = const [],
    this.picker = '',
    this.completedAtMs = 0,
    this.itemCount = 0,
    this.totalQty = 0,
    this.pickedQty = 0,
    this.notPickedQty = 0,
    this.shortLines = 0,
    this.packs = const [],
  });

  final int id;
  final String orderNumber;
  final String groupName;
  final String category;
  final String mode;
  final String? pickBin;
  final List<String> bins;
  final String picker;
  final int completedAtMs;
  final int itemCount;
  final int totalQty;
  final int pickedQty;
  final int notPickedQty;
  final int shortLines;
  final List<PickedPack> packs;

  factory CompletedOrderRow.fromJson(Map<String, dynamic> json) {
    return CompletedOrderRow(
      id: (json['id'] as num?)?.toInt() ?? 0,
      orderNumber: (json['orderNumber'] as String?) ?? '',
      groupName: (json['groupName'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'standard',
      mode: (json['mode'] as String?) ?? 'ambient',
      pickBin: json['pickBin'] as String?,
      bins: ((json['bins'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      picker: (json['picker'] as String?) ?? '',
      completedAtMs: (json['completedAtMs'] as num?)?.toInt() ?? 0,
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      totalQty: (json['totalQty'] as num?)?.toInt() ?? 0,
      pickedQty: (json['pickedQty'] as num?)?.toInt() ?? 0,
      notPickedQty: (json['notPickedQty'] as num?)?.toInt() ?? 0,
      shortLines: (json['shortLines'] as num?)?.toInt() ?? 0,
      packs: ((json['packs'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PickedPack.fromJson)
          .toList(),
    );
  }
}

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.sku,
    required this.gtin,
    required this.name,
    required this.unit,
    required this.batchLot,
    required this.expiryDate,
    required this.requiresColdChain,
    required this.stock,
    required this.locationBarcode,
    required this.isExpired,
    required this.isLowStock,
  });

  final int id;
  final String sku;
  final String gtin;
  final String name;
  final String unit;
  final String batchLot;
  final String expiryDate;
  final bool requiresColdChain;
  final int stock;
  final String locationBarcode;
  final bool isExpired;
  final bool isLowStock;

  factory InventoryItem.fromJson(Map<String, dynamic> json) {
    return InventoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      sku: (json['sku'] as String?) ?? '',
      gtin: (json['gtin'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      unit: (json['unit'] as String?) ?? '',
      batchLot: (json['batchLot'] as String?) ?? '',
      expiryDate: (json['expiryDate'] as String?) ?? '',
      requiresColdChain: (json['requiresColdChain'] as bool?) ?? false,
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      locationBarcode: (json['locationBarcode'] as String?) ?? '',
      isExpired: (json['isExpired'] as bool?) ?? false,
      isLowStock: (json['isLowStock'] as bool?) ?? false,
    );
  }
}

class PackingBinStatus {
  const PackingBinStatus({
    required this.qrCode,
    required this.label,
    required this.status,
    this.orderNumber,
    this.activePicker = '',
    this.cooldownMinsRemaining = 0,
  });

  final String qrCode;
  final String label;
  final String status; // available, in_use, cooldown
  final String? orderNumber;
  final String activePicker;
  final int cooldownMinsRemaining;

  factory PackingBinStatus.fromJson(Map<String, dynamic> json) {
    return PackingBinStatus(
      qrCode: (json['qrCode'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'available',
      orderNumber: json['orderNumber'] as String?,
      activePicker: (json['activePicker'] as String?) ?? '',
      cooldownMinsRemaining:
          (json['cooldownMinsRemaining'] as num?)?.toInt() ?? 0,
    );
  }
}

class HourlyProductivity {
  const HourlyProductivity({
    required this.hourLabel,
    required this.unitsPicked,
    this.ordersCompleted = 0,
    this.wrongScans = 0,
  });

  final String hourLabel;
  final int unitsPicked;
  final int ordersCompleted;
  final int wrongScans;

  factory HourlyProductivity.fromJson(Map<String, dynamic> json) {
    return HourlyProductivity(
      hourLabel: (json['hourLabel'] as String?) ?? '00:00',
      unitsPicked: (json['unitsPicked'] as num?)?.toInt() ?? 0,
      ordersCompleted: (json['ordersCompleted'] as num?)?.toInt() ?? 0,
      wrongScans: (json['wrongScans'] as num?)?.toInt() ?? 0,
    );
  }
}

class AuditEvent {
  const AuditEvent({
    required this.type,
    this.orderNumber = '',
    this.taskId = '',
    required this.bin,
    required this.item,
    required this.barcode,
    required this.detail,
    this.picker = '',
    required this.epochSec,
    required this.uptimeMs,
    required this.offline,
  });

  final String type;
  final String orderNumber;
  final String taskId;
  final String bin;
  final String item;
  final String barcode;
  final String detail;
  final String picker;
  final int epochSec;
  final int uptimeMs;
  final bool offline;

  factory AuditEvent.fromJson(Map<String, dynamic> json) {
    return AuditEvent(
      type: ((json['type'] as String?) ?? 'WRONG_SCAN').toUpperCase(),
      orderNumber: (json['orderNumber'] as String?) ?? '',
      taskId: '${json['taskId'] ?? ''}',
      bin: (json['bin'] as String?) ?? '-',
      item: (json['item'] as String?) ?? '',
      barcode: (json['barcode'] as String?) ?? '',
      detail: (json['detail'] as String?) ?? '',
      picker: (json['picker'] as String?) ?? '',
      epochSec: (json['epochSec'] as num?)?.toInt() ?? 0,
      uptimeMs: (json['uptimeMs'] as num?)?.toInt() ?? 0,
      offline: (json['offline'] as bool?) ?? false,
    );
  }

  String get formattedTimestamp {
    if (epochSec > 1700000000) {
      final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
      return '${dt.hour.toString().padLeft(2, '0')}:'
          '${dt.minute.toString().padLeft(2, '0')}:'
          '${dt.second.toString().padLeft(2, '0')}';
    }
    final sec = uptimeMs ~/ 1000;
    return '+${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  String get isoOrUptime {
    if (epochSec > 1700000000) {
      return DateTime.fromMillisecondsSinceEpoch(epochSec * 1000)
          .toIso8601String();
    }
    return '+${(uptimeMs / 1000).toStringAsFixed(1)}s';
  }
}

class PickRunTask {
  const PickRunTask({
    required this.id,
    required this.sku,
    required this.gtin,
    required this.name,
    required this.batchLot,
    required this.expiryDate,
    required this.requiresColdChain,
    required this.qty,
    required this.pickedQty,
    required this.status,
    required this.locationBarcode,
  });

  final int id;
  final String sku;
  final String gtin;
  final String name;
  final String batchLot;
  final String expiryDate;
  final bool requiresColdChain;
  final int qty;
  final int pickedQty;
  final String status;
  final String locationBarcode;

  bool get isDone => status == 'picked' || status == 'empty' || pickedQty >= qty;

  factory PickRunTask.fromJson(Map<String, dynamic> json) {
    return PickRunTask(
      id: (json['id'] as num?)?.toInt() ?? 0,
      sku: (json['sku'] as String?) ?? '',
      gtin: (json['gtin'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      batchLot: (json['batchLot'] as String?) ?? '',
      expiryDate: (json['expiryDate'] as String?) ?? '',
      requiresColdChain: (json['requiresColdChain'] as bool?) ?? false,
      qty: (json['qty'] as num?)?.toInt() ?? 1,
      pickedQty: (json['pickedQty'] as num?)?.toInt() ?? 0,
      status: (json['status'] as String?) ?? 'pending',
      locationBarcode: (json['locationBarcode'] as String?) ?? '',
    );
  }
}

class PickRunState {
  const PickRunState({
    this.orderId = 0,
    this.orderNumber = '',
    this.groupName = '',
    this.category = 'standard',
    this.status = 'open',
    this.pickingActive = false,
    this.activePicker = '',
    this.stoppedAtMs,
    this.tasks = const [],
    this.bins = const [],
    this.pickedSerials = const [],
  });

  final int orderId;
  final String orderNumber;
  final String groupName;
  final String category;
  final String status;
  final bool pickingActive;
  final String activePicker;
  final int? stoppedAtMs;
  final List<PickRunTask> tasks;
  final List<String> bins;
  final List<String> pickedSerials;

  factory PickRunState.fromJson(Map<String, dynamic> json) {
    final ord = json['order'] as Map<String, dynamic>?;
    return PickRunState(
      orderId: (ord?['id'] as num?)?.toInt() ?? 0,
      orderNumber: (ord?['orderNumber'] as String?) ?? '',
      groupName: (ord?['groupName'] as String?) ?? '',
      category: (ord?['category'] as String?) ?? 'standard',
      status: (ord?['status'] as String?) ?? 'open',
      pickingActive: (ord?['pickingActive'] as bool?) ?? false,
      activePicker: (ord?['activePicker'] as String?) ?? '',
      stoppedAtMs: (ord?['stoppedAtMs'] as num?)?.toInt(),
      tasks: ((json['tasks'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PickRunTask.fromJson)
          .toList(),
      bins: ((json['bins'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      pickedSerials: ((json['pickedSerials'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class MonitorSnapshot {
  const MonitorSnapshot({
    this.serverMode = 'cloud',
    this.todayIso = '',
    this.device = const DeviceStatus(),
    this.kpis = const MonitorKpis(),
    this.orderQueue = const [],
    this.ongoingOrders = const [],
    this.completedOrders = const [],
    this.inventory = const [],
    this.bins = const [],
    this.productivity = const [],
    this.events = const [],
  });

  final String serverMode;
  final String todayIso;
  final DeviceStatus device;
  final MonitorKpis kpis;
  final List<OrderRow> orderQueue;
  final List<OrderRow> ongoingOrders;
  final List<CompletedOrderRow> completedOrders;
  final List<InventoryItem> inventory;
  final List<PackingBinStatus> bins;
  final List<HourlyProductivity> productivity;
  final List<AuditEvent> events;

  factory MonitorSnapshot.fromJson(Map<String, dynamic> json) {
    return MonitorSnapshot(
      serverMode: (json['serverMode'] as String?) ?? 'cloud',
      todayIso: (json['todayIso'] as String?) ?? '',
      device: json['device'] is Map<String, dynamic>
          ? DeviceStatus.fromJson(json['device'] as Map<String, dynamic>)
          : const DeviceStatus(),
      kpis: json['kpis'] is Map<String, dynamic>
          ? MonitorKpis.fromJson(json['kpis'] as Map<String, dynamic>)
          : const MonitorKpis(),
      orderQueue: ((json['orderQueue'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderRow.fromJson)
          .toList(),
      ongoingOrders: ((json['ongoingOrders'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OrderRow.fromJson)
          .toList(),
      completedOrders: ((json['completedOrders'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CompletedOrderRow.fromJson)
          .toList(),
      inventory: ((json['inventory'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(InventoryItem.fromJson)
          .toList(),
      bins: ((json['bins'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PackingBinStatus.fromJson)
          .toList(),
      productivity: ((json['productivity'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HourlyProductivity.fromJson)
          .toList(),
      events: ((json['events'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AuditEvent.fromJson)
          .toList(),
    );
  }
}

String _csvEscape(String value) {
  final needsQuotes = value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  if (!needsQuotes) return value;
  return '"${value.replaceAll('"', '""')}"';
}

String buildAuditCsv(List<AuditEvent> events) {
  final b = StringBuffer();
  b.writeln(
    'Timestamp,Type,Order,Picker,Location/Bin,Item,Barcode,Detail,Cached In Dead Zone',
  );
  for (final e in events) {
    b.writeln(
      [
        e.isoOrUptime,
        e.type,
        e.orderNumber,
        e.picker,
        e.bin,
        e.item,
        e.barcode,
        e.detail,
        e.offline ? 'YES' : 'NO',
      ].map(_csvEscape).join(','),
    );
  }
  return b.toString();
}
