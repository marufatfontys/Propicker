import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/picker_models.dart';
import '../services/mock_wristband_engine.dart';
import '../services/scanner_api_service.dart';

class DashboardController extends ChangeNotifier {
  DashboardController({
    ScannerApiService? apiService,
    MockWristbandEngine? mockEngine,
    String? initialBaseUrl,
    bool autoStartPolling = true,
    this.pollInterval = const Duration(seconds: 2),
  })  : _api = apiService ?? ScannerApiService(),
        _mock = mockEngine ?? MockWristbandEngine(),
        _baseUrl = ScannerApiService.normalizeBaseUrl(
          initialBaseUrl ?? ScannerApiService.defaultBaseUrl(),
        ) {
    if (autoStartPolling) {
      startPolling();
    }
  }

  final ScannerApiService _api;
  final MockWristbandEngine _mock;
  final Duration pollInterval;

  Timer? _pollTimer;
  bool _isPolling = false;
  bool _disposed = false;

  String _baseUrl;
  bool _demoMode = false;
  bool _serverReachable = false;
  bool _isConnected = false;
  bool _isMutating = false;
  int _lastSeenBurstId = 0;
  ScannerState _state = const ScannerState();
  DateTime? _lastSyncedAt;
  String? _lastError;
  String? _syncNotice;

  String get baseUrl => _baseUrl;
  bool get demoMode => _demoMode;
  bool get serverReachable => _serverReachable;
  bool get isConnected => _isConnected;
  bool get isMutating => _isMutating;
  ScannerState get state => _state;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  String? get syncNotice => _syncNotice;

  bool get isCloudBackend => !_demoMode && _serverReachable && _state.isCloudServer;

  bool get simulatedDeadZone => _demoMode && _mock.inDeadZone;
  int get simulatedBufferedEvents =>
      _demoMode ? _mock.bufferedOfflineEvents : 0;

  void startPolling() {
    _pollTimer?.cancel();
    pollNow();
    _pollTimer = Timer.periodic(pollInterval, (_) {
      pollNow();
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> pollNow() async {
    if (_isPolling || _disposed) return;
    _isPolling = true;

    try {
      final fetched = _demoMode
          ? _mock.pollState()
          : await _api.fetchState(_baseUrl);
      if (_disposed) return;

      final wasConnected = _isConnected;
      final deviceOnline = _demoMode
          ? true
          : (fetched.isCloudServer
              ? (fetched.deviceConnected ?? false)
              : true);

      _state = fetched;
      _serverReachable = true;
      _isConnected = deviceOnline;
      if (deviceOnline) {
        _lastSyncedAt = DateTime.now();
      }
      _lastError = null;

      if (fetched.isCloudServer) {
        if (fetched.lastSyncBurstId > _lastSeenBurstId &&
            fetched.syncedEventsCount > 0) {
          _lastSeenBurstId = fetched.lastSyncBurstId;
          _syncNotice =
              'Wristband reconnected: synced ${fetched.syncedEventsCount} cached dead-zone '
              'event${fetched.syncedEventsCount == 1 ? '' : 's'} to EduCloud.';
        } else if (!wasConnected && deviceOnline) {
          _syncNotice = null;
        }
      } else {
        if (fetched.syncedEventsCount > 0) {
          _syncNotice =
              'Reconnected: synced ${fetched.syncedEventsCount} cached dead-zone '
              'event${fetched.syncedEventsCount == 1 ? '' : 's'} from wristband.';
        } else if (!wasConnected) {
          _syncNotice = null;
        }
      }
      notifyListeners();
    } catch (e) {
      if (_disposed) return;
      _serverReachable = false;
      _isConnected = false;
      _lastError = e.toString();
      notifyListeners();
    } finally {
      _isPolling = false;
    }
  }

  Future<void> updateBaseUrl(String rawUrl) async {
    _baseUrl = ScannerApiService.normalizeBaseUrl(rawUrl);
    _syncNotice = null;
    notifyListeners();
    if (!_demoMode) {
      await pollNow();
    }
  }

  Future<void> setDemoMode(bool enabled) async {
    if (_demoMode == enabled) return;
    _demoMode = enabled;
    _syncNotice = null;
    _lastError = null;
    if (!enabled) {
      _isConnected = false;
    }
    notifyListeners();
    await pollNow();
  }

  Future<String> addTask({
    required String bin,
    required String item,
    required String barcode,
    required int qtyReq,
  }) async {
    final nextIdNum = _state.tasks.length + 101;
    final newTask = PickTask(
      id: 'T-$nextIdNum',
      bin: bin.trim(),
      item: item.trim(),
      barcode: barcode.trim(),
      qtyReq: qtyReq < 1 ? 1 : qtyReq,
    );
    final updatedList = [..._state.tasks, newTask];
    return _pushTaskList(updatedList, 'Added ${newTask.bin} (${newTask.item})');
  }

  Future<String> deleteTask(String taskId) async {
    final updatedList = _state.tasks.where((t) => t.id != taskId).toList();
    return _pushTaskList(updatedList, 'Removed task $taskId from pick wave');
  }

  Future<String> loadDemoWave() async {
    final demoTasks = createDemoPickWave();
    return _pushTaskList(
      demoTasks,
      'Loaded ${demoTasks.length}-task demo pick wave',
    );
  }

  Future<String> resetWave() async {
    _isMutating = true;
    notifyListeners();
    try {
      if (_demoMode) {
        _mock.resetWave();
      } else {
        await _api.resetWave(_baseUrl);
      }
      await pollNow();
      return 'Pick wave reset — all tasks set to PENDING (0 picked).';
    } catch (e) {
      return 'Could not reset wave: $e';
    } finally {
      _isMutating = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<String> clearLogs() async {
    _isMutating = true;
    notifyListeners();
    try {
      if (_demoMode) {
        _mock.clearLogs();
      } else {
        await _api.clearLogs(_baseUrl);
      }
      await pollNow();
      return 'Cleared shift audit log.';
    } catch (e) {
      return 'Could not clear logs: $e';
    } finally {
      _isMutating = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<String> _pushTaskList(List<PickTask> tasks, String successMsg) async {
    _isMutating = true;
    notifyListeners();
    try {
      if (_demoMode) {
        _mock.pushTasks(tasks);
      } else {
        await _api.pushTasks(_baseUrl, tasks);
      }
      await pollNow();
      return successMsg;
    } catch (e) {
      return 'Could not sync tasks to wristband: $e';
    } finally {
      _isMutating = false;
      if (!_disposed) notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Interactive Demo Mode Wristband Simulator Controls
  // ---------------------------------------------------------------------------

  Future<String> simulateValidScan() async {
    if (!_demoMode) return 'Enable Demo / Mock Mode to simulate wristband scans.';
    final message = _mock.simulateValidScan();
    notifyListeners();
    if (!_mock.inDeadZone) {
      await pollNow();
    }
    return message;
  }

  Future<String> simulateWrongScan() async {
    if (!_demoMode) return 'Enable Demo / Mock Mode to simulate wristband scans.';
    final message = _mock.simulateWrongScan();
    notifyListeners();
    if (!_mock.inDeadZone) {
      await pollNow();
    }
    return message;
  }

  Future<String> simulateEmptyBin() async {
    if (!_demoMode) return 'Enable Demo / Mock Mode to simulate wristband actions.';
    final message = _mock.simulateEmptyBin();
    notifyListeners();
    if (!_mock.inDeadZone) {
      await pollNow();
    }
    return message;
  }

  Future<String> toggleSimulatedDeadZone() async {
    if (!_demoMode) return 'Enable Demo / Mock Mode first.';
    final enteringDeadZone = !_mock.inDeadZone;
    _mock.setDeadZone(enteringDeadZone);
    notifyListeners();
    await pollNow();
    if (enteringDeadZone) {
      return 'Entered simulated Wi-Fi dead zone — scans now cache locally on wristband.';
    }
    return 'Exited dead zone — wristband synced cached events to dashboard.';
  }

  void dismissSyncNotice() {
    _syncNotice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    _api.dispose();
    super.dispose();
  }
}
