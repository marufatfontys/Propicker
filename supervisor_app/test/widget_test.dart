import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:picker_supervisor/controllers/dashboard_controller.dart';
import 'package:picker_supervisor/models/picker_models.dart';
import 'package:picker_supervisor/screens/dashboard_screen.dart';
import 'package:picker_supervisor/services/mock_wristband_engine.dart';
import 'package:picker_supervisor/theme/app_theme.dart';

void main() {
  group('PickTask & CSV serialization', () {
    test('serializes tasks to ESP32 pipe-delimited /tasks.txt format', () {
      const task = PickTask(
        id: 'T-101',
        bin: 'A-01-04',
        item: 'Bolt | M8',
        barcode: 'SKU-1001',
        qtyReq: 3,
        qtyPicked: 1,
        status: TaskStatus.pending,
      );
      expect(
        task.toPipeLine(),
        'T-101|A-01-04|Bolt / M8|SKU-1001|3|1|PENDING',
      );
    });

    test('escapes CSV fields with commas and quotes properly', () {
      final csv = buildAuditLogCsv(const [
        ScanEvent(
          type: ScanEventType.emptyBin,
          taskId: 'T-102',
          bin: 'B-02-01',
          item: 'Sensor, "24V"',
          barcode: 'SKU-2044',
          detail: 'Flagged empty, needs restock',
          epochSec: 1760000000,
          uptimeMs: 5000,
          offline: true,
        ),
      ]);

      expect(csv, contains('Timestamp,Status,Task ID,Bin,Item,Barcode,Detail'));
      expect(csv, contains('"Sensor, ""24V"""'));
      expect(csv, contains('"Flagged empty, needs restock"'));
      expect(csv, contains(',YES,5000'));
    });
  });

  group('MockWristbandEngine dead-zone caching & resync', () {
    test('buffers events in dead zone and burst-syncs upon reconnect', () {
      final engine = MockWristbandEngine();
      final initial = engine.pollState();
      expect(initial.tasks.length, 5);
      expect(initial.events.length, 1);

      // Enter dead zone
      engine.setDeadZone(true);
      expect(() => engine.pollState(), throwsException);

      // Perform offline actions on the simulated wristband
      engine.simulateValidScan(); // Completes T-101 (2/2) and advances to T-102
      engine.simulateWrongScan();
      engine.simulateEmptyBin(); // Marks T-102 EMPTY and advances to T-103

      expect(engine.bufferedOfflineEvents, 3);

      // Exit dead zone — next poll returns all buffered events & resets count
      engine.setDeadZone(false);
      final synced = engine.pollState();
      expect(synced.syncedEventsCount, 3);
      expect(synced.unsyncedEvents, 0);
      expect(synced.events.length, 4);
      expect(synced.events.where((e) => e.offline).length, 3);
      expect(synced.tasks[0].status, TaskStatus.done);
      expect(synced.tasks[1].status, TaskStatus.empty);
      expect(synced.currentTask?.id, 'T-103');
    });
  });

  group('Cloud ServerMode parsing', () {
    test('parses EduCloud heartbeat and burst-sync metadata', () {
      final state = ScannerState.fromJson({
        'serverMode': 'cloud',
        'deviceConnected': false,
        'deviceLastSeenSecAgo': 15,
        'waveVersion': 3,
        'lastSyncBurstId': 2,
        'syncedEventsCount': 4,
        'tasks': const [],
        'events': const [],
      });
      expect(state.isCloudServer, isTrue);
      expect(state.deviceConnected, isFalse);
      expect(state.deviceLastSeenSecAgo, 15);
      expect(state.waveVersion, 3);
      expect(state.lastSyncBurstId, 2);
      expect(state.syncedEventsCount, 4);
    });
  });

  group('DashboardScreen widget flow', () {
    testWidgets('supports Demo Mode, simulator actions, and Dead Zone toggle', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = DashboardController(autoStartPolling: false);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSupervisorTheme(),
          home: DashboardScreen(controller: controller),
        ),
      );

      expect(find.text('Picker Supervisor'), findsOneWidget);
      expect(find.text('DEAD ZONE — CACHING LOCALLY'), findsOneWidget);
      expect(find.text('Wave Progress'), findsOneWidget);
      expect(find.text('Active Bin'), findsOneWidget);

      // Enable Demo / Mock Mode
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.text('SCANNER SYNCED'), findsOneWidget);
      expect(find.text('Virtual Wristband Simulator (Demo Mode)'), findsOneWidget);
      expect(find.text('A-01-04'), findsWidgets);

      // Toggle simulated dead zone ON
      await tester.tap(find.text('Simulate Dead Zone'));
      await tester.pumpAndSettle();
      expect(find.text('DEAD ZONE — CACHING LOCALLY'), findsOneWidget);

      // Simulate a valid scan while offline
      await tester.tap(find.text('Valid Scan'));
      await tester.pumpAndSettle();
      expect(find.text('DEAD ZONE — CACHING LOCALLY (1)'), findsOneWidget);

      // Exit dead zone & burst-sync
      await tester.tap(find.text('Exit Dead Zone & Sync (1)'));
      await tester.pumpAndSettle();
      expect(find.text('SCANNER SYNCED'), findsOneWidget);
      expect(find.textContaining('Reconnected: synced 1 cached'), findsOneWidget);
    });
  });
}
