import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/pharma_models.dart';
import '../services/demo_monitor_engine.dart';
import '../services/pharma_api_service.dart';

class MonitorController extends ChangeNotifier {
  MonitorController({
    PharmaApiService? api,
    DemoMonitorEngine? demoEngine,
    String? initialBaseUrl,
    bool autoStartPolling = true,
    this.pollInterval = const Duration(seconds: 2),
  })  : _api = api ?? PharmaApiService(),
        _demo = demoEngine ?? DemoMonitorEngine(),
        _baseUrl = PharmaApiService.normalizeBaseUrl(
          initialBaseUrl ?? PharmaApiService.defaultBaseUrl(),
        ) {
    if (autoStartPolling) startPolling();
  }

  final PharmaApiService _api;
  final DemoMonitorEngine _demo;
  final Duration pollInterval;

  Timer? _timer;
  bool _isPolling = false;
  bool _disposed = false;

  String _baseUrl;
  bool _demoMode = false;
  bool _serverReachable = false;
  String? _modeFilter; // null = all, 'ambient', 'cool'
  // 0: Open Orders, 1: Now Being Picked, 2: Completed Picks, 3: Products/Hour, 4: Stock/Expiry
  int _selectedTab = 0;
  int _lastSeenBurstId = 0;
  String? _syncNotice;
  DateTime? _lastPollAt;
  MonitorSnapshot _snapshot = const MonitorSnapshot();

  String get baseUrl => _baseUrl;
  bool get demoMode => _demoMode;
  bool get serverReachable => _serverReachable;
  String? get modeFilter => _modeFilter;
  int get selectedTab => _selectedTab;
  String? get syncNotice => _syncNotice;
  DateTime? get lastPollAt => _lastPollAt;
  MonitorSnapshot get snapshot => _snapshot;

  bool get wristbandSynced =>
      _demoMode ? !_demo.inDeadZone : (_serverReachable && _snapshot.device.connected);

  bool get simulatedDeadZone => _demoMode && _demo.inDeadZone;
  int get simulatedBuffered => _demoMode ? _demo.bufferedEvents : 0;

  void startPolling() {
    _timer?.cancel();
    pollNow();
    _timer = Timer.periodic(pollInterval, (_) => pollNow());
  }

  void setTab(int index) {
    if (_selectedTab == index) return;
    _selectedTab = index;
    notifyListeners();
  }

  Future<void> setModeFilter(String? mode) async {
    _modeFilter = mode;
    notifyListeners();
    await pollNow();
  }

  Future<void> updateBaseUrl(String raw) async {
    _baseUrl = PharmaApiService.normalizeBaseUrl(raw);
    _syncNotice = null;
    notifyListeners();
    if (!_demoMode) await pollNow();
  }

  Future<void> setDemoMode(bool enabled) async {
    if (_demoMode == enabled) return;
    _demoMode = enabled;
    _syncNotice = null;
    notifyListeners();
    await pollNow();
  }

  Future<void> pollNow() async {
    if (_isPolling || _disposed) return;
    _isPolling = true;
    try {
      final fetched = _demoMode
          ? _demo.snapshot(mode: _modeFilter)
          : await _api.fetchMonitor(_baseUrl, mode: _modeFilter);
      if (_disposed) return;

      _snapshot = fetched;
      _serverReachable = true;
      _lastPollAt = DateTime.now();

      if (fetched.device.lastSyncBurstId > _lastSeenBurstId &&
          fetched.device.syncedEventsCount > 0) {
        _lastSeenBurstId = fetched.device.lastSyncBurstId;
        final n = fetched.device.syncedEventsCount;
        _syncNotice =
            'Wristband reconnected: synced $n cached dead-zone event${n == 1 ? '' : 's'} into SQLite.';
      }
      notifyListeners();
    } catch (_) {
      if (_disposed) return;
      _serverReachable = false;
      notifyListeners();
    } finally {
      _isPolling = false;
    }
  }

  // PickRun / Floor Controls
  Future<PickRunState> fetchPickRun(int orderId) async {
    return _api.fetchPickRun(_baseUrl, orderId);
  }

  Future<ApiActionResult> assignBin(int orderId, String binCode) async {
    final res = await _api.assignBin(_baseUrl, orderId, binCode);
    await pollNow();
    return res;
  }

  Future<ApiActionResult> addBin(int orderId, String binCode) async {
    final res = await _api.addBin(_baseUrl, orderId, binCode);
    await pollNow();
    return res;
  }

  Future<String> stopPicking(int orderId, String orderNumber) async {
    if (_demoMode) return 'Stop Picking requires live EduCloud server mode.';
    try {
      final res = await _api.stopPicking(_baseUrl, orderId);
      await pollNow();
      return res.ok
          ? 'Stopped picking $orderNumber (60s resume cooldown started).'
          : (res.message.isEmpty ? 'Could not stop picking.' : res.message);
    } catch (e) {
      return 'Error stopping order: $e';
    }
  }

  Future<ApiActionResult> confirmPick({
    required int taskId,
    required String scannedLocation,
    required String scannedSku,
    String? gtin,
    String? batch,
    String? expiry,
    String? serial,
  }) async {
    final res = await _api.confirmPick(
      _baseUrl,
      taskId: taskId,
      scannedLocation: scannedLocation,
      scannedSku: scannedSku,
      gtin: gtin,
      batch: batch,
      expiry: expiry,
      serial: serial,
    );
    await pollNow();
    return res;
  }

  Future<ApiActionResult> skipTask(int taskId) async {
    final res = await _api.skipTask(_baseUrl, taskId);
    await pollNow();
    return res;
  }

  Future<String> restockProduct(int productId, String name, int delta) async {
    try {
      final res = _demoMode
          ? _demo.restock(productId, delta)
          : await _api.restockProduct(_baseUrl, productId, delta);
      await pollNow();
      return res.ok ? 'Restocked $name (+$delta units).' : res.message;
    } catch (e) {
      return 'Restock failed: $e';
    }
  }

  Future<String> releaseBin(String qrCode) async {
    try {
      final res = _demoMode
          ? _demo.releaseBin(qrCode)
          : await _api.releaseBin(_baseUrl, qrCode);
      await pollNow();
      return res.ok ? 'Released $qrCode early — ready for immediate reuse.' : res.message;
    } catch (e) {
      return 'Release failed: $e';
    }
  }

  Future<String> clearLogs() async {
    try {
      if (_demoMode) {
        _demo.clearLogs();
      } else {
        await _api.clearLogs(_baseUrl);
      }
      await pollNow();
      return 'Cleared shift audit log.';
    } catch (e) {
      return 'Could not clear logs: $e';
    }
  }

  // Demo Mode simulator triggers
  Future<String> demoSimulatePick() async {
    final msg = _demo.simulatePickUnit();
    await pollNow();
    return msg;
  }

  Future<String> demoSimulateExpired() async {
    final msg = _demo.simulateWrongScan();
    await pollNow();
    return msg;
  }

  Future<String> demoToggleDeadZone() async {
    _demo.toggleDeadZone();
    await pollNow();
    return _demo.inDeadZone
        ? 'Entered simulated Wi-Fi dead zone — wristband scans now queue locally.'
        : 'Exited dead zone — burst-synced cached events.';
  }

  void dismissSyncNotice() {
    _syncNotice = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _api.dispose();
    super.dispose();
  }
}
