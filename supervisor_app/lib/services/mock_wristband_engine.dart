import '../models/picker_models.dart';
import 'scanner_api_service.dart';

/// Simulates the ESP32-S3 wristband + LittleFS dead-zone cache for hardware-free testing.
class MockWristbandEngine {
  MockWristbandEngine() : _bootTime = DateTime.now() {
    _tasks = List<PickTask>.from(createDemoPickWave());
    _seedInitialActivity();
  }

  final DateTime _bootTime;
  List<PickTask> _tasks = [];
  final List<ScanEvent> _events = [];
  int _currentIndex = 0;
  String _lastScanned = '';
  int _unsyncedEvents = 0;
  bool _inDeadZone = false;

  bool get inDeadZone => _inDeadZone;
  int get bufferedOfflineEvents => _unsyncedEvents;

  void _seedInitialActivity() {
    if (_tasks.isEmpty) return;
    // Start demo with 1 pick already logged so KPIs and Audit Log look alive immediately
    final first = _tasks[0].copyWith(qtyPicked: 1);
    _tasks[0] = first;
    _lastScanned = first.barcode;
    _events.add(
      ScanEvent(
        type: ScanEventType.picked,
        taskId: first.id,
        bin: first.bin,
        item: first.item,
        barcode: first.barcode,
        detail: 'Qty 1/${first.qtyReq} (Auto-Sensing)',
        epochSec: DateTime.now().millisecondsSinceEpoch ~/ 1000 - 25,
        uptimeMs: 14200,
        offline: false,
      ),
    );
  }

  int get _uptimeMs => DateTime.now().difference(_bootTime).inMilliseconds;
  int get _nowEpochSec => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  void setDeadZone(bool enabled) {
    _inDeadZone = enabled;
  }

  ScannerState pollState() {
    if (_inDeadZone) {
      throw ScannerApiException(
        'Simulated warehouse Wi-Fi dead zone — wristband caching locally',
      );
    }
    final flushed = _unsyncedEvents;
    _unsyncedEvents = 0;

    final current = (_tasks.isNotEmpty &&
            _currentIndex >= 0 &&
            _currentIndex < _tasks.length)
        ? _tasks[_currentIndex]
        : null;

    return ScannerState(
      currentTask: current,
      currentIndex: _currentIndex,
      lastScanned: _lastScanned,
      unsyncedEvents: 0,
      syncedEventsCount: flushed,
      uptimeMs: _uptimeMs,
      apIp: '192.168.4.1 (SIM)',
      staIp: '',
      tasks: List<PickTask>.unmodifiable(_tasks),
      events: List<ScanEvent>.unmodifiable(_events),
    );
  }

  void pushTasks(List<PickTask> tasks) {
    if (_inDeadZone) {
      throw ScannerApiException(
        'Wristband is in a dead zone — exit Dead Zone to push new tasks',
      );
    }
    _tasks = List<PickTask>.from(tasks);
    _selectFirstPendingOrZero();
  }

  void resetWave() {
    if (_inDeadZone) {
      throw ScannerApiException(
        'Wristband is in a dead zone — exit Dead Zone to reset wave',
      );
    }
    _tasks = _tasks
        .map((t) => t.copyWith(qtyPicked: 0, status: TaskStatus.pending))
        .toList();
    _currentIndex = 0;
    _lastScanned = '';
  }

  void clearLogs() {
    if (_inDeadZone) {
      throw ScannerApiException(
        'Wristband is in a dead zone — exit Dead Zone to clear logs',
      );
    }
    _events.clear();
    _unsyncedEvents = 0;
  }

  /// Simulates an auto-detected matching QR/barcode scan on the wristband.
  String simulateValidScan() {
    if (_tasks.isEmpty) {
      return 'No tasks loaded on wristband.';
    }
    final task = _tasks[_currentIndex];
    if (task.status != TaskStatus.pending) {
      _advanceToNextPending();
      final next = _tasks[_currentIndex];
      if (next.status != TaskStatus.pending) {
        return 'All tasks in this wave are already completed or flagged empty.';
      }
      return simulateValidScan();
    }

    final nextPicked = task.qtyPicked + 1;
    final completed = nextPicked >= task.qtyReq;
    final updated = task.copyWith(
      qtyPicked: completed ? task.qtyReq : nextPicked,
      status: completed ? TaskStatus.done : TaskStatus.pending,
    );
    _tasks[_currentIndex] = updated;
    _lastScanned = updated.barcode;

    final detail =
        'Qty ${updated.qtyPicked}/${updated.qtyReq}${completed ? ' (Task DONE)' : ''}';
    _appendEvent(
      type: ScanEventType.picked,
      taskId: updated.id,
      bin: updated.bin,
      item: updated.item,
      barcode: updated.barcode,
      detail: detail,
    );

    if (completed) {
      _advanceToNextPending();
    }

    return _inDeadZone
        ? 'Cached PICKED (${updated.bin}) to LittleFS — $_unsyncedEvents unsynced'
        : 'Picked ${updated.bin} ($detail)';
  }

  /// Simulates scanning the wrong barcode for the active bin.
  String simulateWrongScan() {
    const wrongCode = 'SKU-9999-ERR';
    _lastScanned = wrongCode;
    final task = _tasks.isNotEmpty ? _tasks[_currentIndex] : null;
    _appendEvent(
      type: ScanEventType.wrongScan,
      taskId: task?.id ?? '',
      bin: task?.bin ?? '-',
      item: task?.item ?? 'No Active Task',
      barcode: wrongCode,
      detail: task != null ? 'Expected ${task.barcode}' : 'No active wave',
    );
    return _inDeadZone
        ? 'Cached WRONG_SCAN to LittleFS — $_unsyncedEvents unsynced'
        : 'Logged WRONG_SCAN ($wrongCode)';
  }

  /// Simulates pressing EMPTY on the wristband touchscreen.
  String simulateEmptyBin() {
    if (_tasks.isEmpty) {
      return 'No tasks loaded on wristband.';
    }
    final task = _tasks[_currentIndex];
    final updated = task.copyWith(status: TaskStatus.empty);
    _tasks[_currentIndex] = updated;
    _appendEvent(
      type: ScanEventType.emptyBin,
      taskId: updated.id,
      bin: updated.bin,
      item: updated.item,
      barcode: updated.barcode,
      detail: 'Flagged empty on wristband',
    );
    _advanceToNextPending();
    return _inDeadZone
        ? 'Cached EMPTY_BIN (${updated.bin}) to LittleFS — $_unsyncedEvents unsynced'
        : 'Flagged ${updated.bin} as EMPTY_BIN';
  }

  void _appendEvent({
    required ScanEventType type,
    required String taskId,
    required String bin,
    required String item,
    required String barcode,
    required String detail,
  }) {
    _events.add(
      ScanEvent(
        type: type,
        taskId: taskId,
        bin: bin,
        item: item,
        barcode: barcode,
        detail: detail,
        epochSec: _nowEpochSec,
        uptimeMs: _uptimeMs,
        offline: _inDeadZone,
      ),
    );
    if (_inDeadZone) {
      _unsyncedEvents++;
    }
  }

  void _selectFirstPendingOrZero() {
    for (var i = 0; i < _tasks.length; i++) {
      if (_tasks[i].status == TaskStatus.pending) {
        _currentIndex = i;
        return;
      }
    }
    _currentIndex = 0;
  }

  void _advanceToNextPending() {
    if (_tasks.isEmpty) {
      _currentIndex = 0;
      return;
    }
    for (var step = 1; step <= _tasks.length; step++) {
      final idx = (_currentIndex + step) % _tasks.length;
      if (_tasks[idx].status == TaskStatus.pending) {
        _currentIndex = idx;
        return;
      }
    }
    _currentIndex = (_currentIndex + 1) % _tasks.length;
  }
}
