import '../models/pharma_models.dart';
import 'pharma_api_service.dart';

/// Offline in-browser PharmaPick demo simulator (used only when Demo Mode is ON).
class DemoMonitorEngine {
  DemoMonitorEngine() {
    _initDemoData();
  }

  bool _deadZone = false;
  int _bufferedEvents = 0;
  int _burstId = 0;
  int _lastBurstCount = 0;

  late List<InventoryItem> _inventory;
  late List<OrderRow> _queue;
  late List<CompletedOrderRow> _completed;
  late List<PackingBinStatus> _bins;
  late List<HourlyProductivity> _productivity;
  late List<AuditEvent> _events;

  bool get inDeadZone => _deadZone;
  int get bufferedEvents => _bufferedEvents;

  void _initDemoData() {
    final now = DateTime.now();
    final nowSec = now.millisecondsSinceEpoch ~/ 1000;

    _inventory = const [
      InventoryItem(
        id: 1,
        sku: 'PHL-1001',
        gtin: '09506000000018',
        name: 'Paracetamol 500mg Tablets',
        unit: 'box (30)',
        batchLot: 'LOT-2701-A',
        expiryDate: '2028-06-30',
        requiresColdChain: false,
        stock: 46,
        locationBarcode: '1.1.1.1',
        isExpired: false,
        isLowStock: false,
      ),
      InventoryItem(
        id: 6,
        sku: 'PHL-1006',
        gtin: '09506000000063',
        name: 'Lisinopril 10mg Tablets',
        unit: 'box (30)',
        batchLot: 'LOT-2706-D',
        expiryDate: '2027-12-31',
        requiresColdChain: false,
        stock: 7,
        locationBarcode: '1.1.3.2',
        isExpired: false,
        isLowStock: true,
      ),
      InventoryItem(
        id: 14,
        sku: 'PHL-1014',
        gtin: '09506000000148',
        name: 'Amoxicillin 500mg (EXPIRED DEMO)',
        unit: 'box (21)',
        batchLot: 'LOT-2409-EXP',
        expiryDate: '2025-10-31',
        requiresColdChain: false,
        stock: 18,
        locationBarcode: '1.2.3.2',
        isExpired: true,
        isLowStock: false,
      ),
      InventoryItem(
        id: 15,
        sku: 'PHL-2001',
        gtin: '09506000000155',
        name: 'Insulin Glargine 100U/mL Pen',
        unit: 'pack (5 pens)',
        batchLot: 'COLD-2701-A',
        expiryDate: '2027-08-31',
        requiresColdChain: true,
        stock: 34,
        locationBarcode: '2.1.1.1',
        isExpired: false,
        isLowStock: false,
      ),
    ];

    _queue = [
      OrderRow(
        id: 101,
        orderNumber: 'RX-1001',
        groupName: 'Group1',
        category: 'standard',
        mode: 'ambient',
        status: 'picking',
        pickBin: 'PCK-BIN-001',
        bins: const ['PCK-BIN-001'],
        pickingActive: true,
        activePicker: 'M. Chen',
        createdAtMs: now.millisecondsSinceEpoch - 12 * 60 * 1000,
        itemCount: 3,
        pickedLines: 1,
        totalQty: 4,
        pickedQty: 2,
      ),
      OrderRow(
        id: 102,
        orderNumber: 'RX-1002',
        groupName: 'Group3',
        category: 'd2p',
        mode: 'ambient',
        status: 'open',
        createdAtMs: now.millisecondsSinceEpoch - 9 * 60 * 1000,
        itemCount: 2,
        totalQty: 3,
      ),
      OrderRow(
        id: 103,
        orderNumber: 'RX-1003-B',
        groupName: 'Group2',
        category: 'standard',
        mode: 'cool',
        status: 'open',
        createdAtMs: now.millisecondsSinceEpoch - 5 * 60 * 1000,
        itemCount: 2,
        totalQty: 3,
      ),
    ];

    _completed = [
      CompletedOrderRow(
        id: 100,
        orderNumber: 'RX-1000',
        groupName: 'Group1',
        category: 'standard',
        mode: 'ambient',
        pickBin: 'PCK-BIN-020',
        bins: const ['PCK-BIN-020'],
        picker: 'M. Chen',
        completedAtMs: now.millisecondsSinceEpoch - 32 * 60 * 1000,
        itemCount: 2,
        totalQty: 3,
        pickedQty: 3,
        packs: const [
          PickedPack(
            serial: 'SN-DEMO-1001A',
            batch: 'LOT-2701-A',
            expiry: '2028-06-30',
            gtin: '09506000000018',
          ),
          PickedPack(
            serial: 'SN-DEMO-1001B',
            batch: 'LOT-2701-A',
            expiry: '2028-06-30',
            gtin: '09506000000018',
          ),
        ],
      ),
    ];

    _bins = [
      const PackingBinStatus(
        qrCode: 'PCK-BIN-001',
        label: 'Packing Bin 001',
        status: 'in_use',
        orderNumber: 'RX-1001',
        activePicker: 'M. Chen',
      ),
      const PackingBinStatus(
        qrCode: 'PCK-BIN-002',
        label: 'Packing Bin 002',
        status: 'available',
      ),
      const PackingBinStatus(
        qrCode: 'PCK-BIN-020',
        label: 'Packing Bin 020',
        status: 'cooldown',
        cooldownMinsRemaining: 88,
      ),
    ];

    _productivity = List.generate(8, (i) {
      final h = (now.hour - (7 - i) + 24) % 24;
      const sample = [5, 11, 16, 13, 19, 14, 18, 7];
      return HourlyProductivity(
        hourLabel: '${h.toString().padLeft(2, '0')}:00',
        unitsPicked: sample[i],
        ordersCompleted: sample[i] ~/ 4,
      );
    });

    _events = [
      AuditEvent(
        type: 'LOGIN',
        bin: '-',
        item: 'M. Chen',
        barcode: 'EMP-001',
        detail: 'Logged in via Employee QR',
        picker: 'M. Chen',
        epochSec: nowSec - 240,
        uptimeMs: 12000,
        offline: false,
      ),
      AuditEvent(
        type: 'PICKED',
        orderNumber: 'RX-1001',
        taskId: '1',
        bin: '1.1.1.1',
        item: 'Paracetamol 500mg Tablets',
        barcode: 'SN-LIVE-2001',
        detail: 'Qty 2/2 · GS1 SN-LIVE-2001 (exp 2028-06-30)',
        picker: 'M. Chen',
        epochSec: nowSec - 45,
        uptimeMs: 85000,
        offline: false,
      ),
    ];
  }

  void toggleDeadZone() {
    _deadZone = !_deadZone;
    if (!_deadZone && _bufferedEvents > 0) {
      _lastBurstCount = _bufferedEvents;
      _bufferedEvents = 0;
      _burstId++;
    }
  }

  String simulatePickUnit() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final current = _productivity.last;
    _productivity[_productivity.length - 1] = HourlyProductivity(
      hourLabel: current.hourLabel,
      unitsPicked: current.unitsPicked + 1,
      ordersCompleted: current.ordersCompleted,
    );
    _events.add(
      AuditEvent(
        type: 'PICKED',
        orderNumber: 'RX-1001',
        bin: '1.1.1.1',
        item: 'Paracetamol 500mg Tablets',
        barcode: 'SN-SIM-${nowSec % 9999}',
        detail: 'Simulated GS1 pack pick',
        picker: 'M. Chen',
        epochSec: nowSec,
        uptimeMs: 99000,
        offline: _deadZone,
      ),
    );
    if (_deadZone) _bufferedEvents++;
    return _deadZone
        ? 'Cached simulated pick in dead zone ($_bufferedEvents queued)'
        : 'Simulated GS1 pack pick (+1 unit/hr)';
  }

  String simulateWrongScan() {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    _events.add(
      AuditEvent(
        type: 'WRONG_SCAN',
        orderNumber: 'RX-1001',
        bin: '1.2.3.2',
        item: 'Amoxicillin 500mg (EXPIRED DEMO)',
        barcode: '01095060000001481725103110LOT-2409-EXP',
        detail: 'Expired pack: expiry 2025-10-31 is in the past.',
        picker: 'M. Chen',
        epochSec: nowSec,
        uptimeMs: 105000,
        offline: _deadZone,
      ),
    );
    if (_deadZone) _bufferedEvents++;
    return 'Simulated EXPIRED PACK rejection';
  }

  ApiActionResult restock(int productId, int delta) {
    _inventory = _inventory.map((p) {
      if (p.id != productId) return p;
      final next = p.stock + delta;
      return InventoryItem(
        id: p.id,
        sku: p.sku,
        gtin: p.gtin,
        name: p.name,
        unit: p.unit,
        batchLot: p.batchLot,
        expiryDate: p.expiryDate,
        requiresColdChain: p.requiresColdChain,
        stock: next,
        locationBarcode: p.locationBarcode,
        isExpired: p.isExpired,
        isLowStock: next < 10,
      );
    }).toList();
    return const ApiActionResult(ok: true);
  }

  ApiActionResult releaseBin(String qr) {
    _bins = _bins.map((b) {
      if (b.qrCode != qr) return b;
      return PackingBinStatus(
        qrCode: b.qrCode,
        label: b.label,
        status: 'available',
      );
    }).toList();
    return const ApiActionResult(ok: true);
  }

  void clearLogs() {
    _events.clear();
    _bufferedEvents = 0;
  }

  MonitorSnapshot snapshot({String? mode}) {
    final filteredQueue = mode == null
        ? _queue
        : _queue.where((o) => o.mode == mode).toList();
    final ongoing = filteredQueue.where((o) => o.pickingActive).toList();
    final totalUnits =
        _productivity.fold<int>(0, (s, p) => s + p.unitsPicked);

    return MonitorSnapshot(
      serverMode: 'cloud',
      device: DeviceStatus(
        connected: !_deadZone,
        lastSeenSecAgo: _deadZone ? 19 : 1,
        activePicker: 'M. Chen',
        activeMode: 'ambient',
        activeOrderId: 101,
        activeOrderNumber: 'RX-1001',
        lastScanned: _events.isNotEmpty ? _events.last.barcode : '',
        syncedEventsCount: _lastBurstCount,
        lastSyncBurstId: _burstId,
      ),
      kpis: MonitorKpis(
        openOrders: filteredQueue.where((o) => !o.pickingActive).length,
        ongoingOrders: ongoing.length,
        completedOrders: _completed.length,
        unitsPickedToday: totalUnits,
        avgUnitsPerHour: (totalUnits / _productivity.length).round(),
        currentHourUnits: _productivity.last.unitsPicked,
        lowStockCount:
            _inventory.where((i) => i.isLowStock || i.isExpired).length,
        emptyBinsFlagged:
            _events.where((e) => e.type == 'EMPTY_BIN').length,
      ),
      orderQueue: List.unmodifiable(filteredQueue),
      ongoingOrders: List.unmodifiable(ongoing),
      completedOrders: List.unmodifiable(_completed),
      inventory: List.unmodifiable(_inventory),
      bins: List.unmodifiable(_bins),
      productivity: List.unmodifiable(_productivity),
      events: List.unmodifiable(_events),
    );
  }
}
