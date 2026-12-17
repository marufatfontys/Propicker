import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:picker_supervisor/controllers/monitor_controller.dart';
import 'package:picker_supervisor/models/pharma_models.dart';
import 'package:picker_supervisor/screens/monitor_screen.dart';
import 'package:picker_supervisor/theme/app_theme.dart';
import 'package:picker_supervisor/utils/gs1_parser.dart';

void main() {
  group('GS1 DataMatrix parser & Audit CSV', () {
    test('parses GS1 DataMatrix with and without FNC1 separator', () {
      const withGs = ']d201095060000000181728063010LOT-2701-A\x1D21SN-9001';
      final p1 = Gs1Parser.parse(withGs);
      expect(p1, isNotNull);
      expect(p1!.gtin, '09506000000018');
      expect(p1.expiry, '2028-06-30');
      expect(p1.batch, 'LOT-2701-A');
      expect(p1.serial, 'SN-9001');
      expect(Gs1Parser.isExpired(p1.expiry), isFalse);

      const withoutGs = '01095060000001481725103110LOT-2409-EXP21SN-EXP1';
      final p2 = Gs1Parser.parse(withoutGs);
      expect(p2, isNotNull);
      expect(p2!.expiry, '2025-10-31');
      expect(p2.batch, 'LOT-2409-EXP');
      expect(p2.serial, 'SN-EXP1');
      expect(Gs1Parser.isExpired(p2.expiry), isTrue);
    });

    test('escapes CSV fields properly', () {
      final csv = buildAuditCsv(const [
        AuditEvent(
          type: 'PICKED',
          orderNumber: 'RX-1001',
          bin: '1.1.1.1',
          item: 'Paracetamol, "500mg"',
          barcode: 'SN-1',
          detail: 'Qty 1/2',
          picker: 'M. Chen',
          epochSec: 1765890000,
          uptimeMs: 5000,
          offline: true,
        ),
      ]);
      expect(csv, contains('"Paracetamol, ""500mg"""'));
      expect(csv, contains(',YES'));
    });
  });

  group('MonitorScreen light theme & clickable KPI block navigation', () {
    testWidgets(
      'uses light theme and navigates all 5 sections via clickable KPI blocks in Demo Mode',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1024);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final theme = buildSupervisorTheme();
        expect(theme.brightness, Brightness.light);
        expect(theme.scaffoldBackgroundColor, AppColors.background);

        final ctrl = MonitorController(autoStartPolling: false);
        addTearDown(ctrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MonitorScreen(controller: ctrl),
          ),
        );

        expect(find.text('PharmaPick Supervisor'), findsOneWidget);
        // All 5 big clickable KPI blocks are always visible
        expect(find.text('Open Orders'), findsOneWidget);
        expect(find.text('Now Being Picked'), findsOneWidget);
        expect(find.text('Completed Picks'), findsOneWidget);
        expect(find.text('Products / Hour'), findsOneWidget);
        expect(find.text('Stock / Expiry'), findsOneWidget);
        // Old small top tab labels are removed
        expect(find.text('Order Queue & Overview'), findsNothing);
        expect(find.text('Stock & Packing Bins'), findsNothing);
        // Default view (Block 0) shows Live Order Queue
        expect(find.text('Live Order Queue'), findsOneWidget);

        // Enable Demo Mode
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();

        expect(find.textContaining('WRISTBAND SYNCED'), findsOneWidget);
        expect(find.text('RX-1001'), findsWidgets);

        // Click Block 1: Now Being Picked
        await tester.tap(find.text('Now Being Picked'));
        await tester.pumpAndSettle();
        expect(ctrl.selectedTab, 1);
        expect(find.text('ESP32-S3 Wearable Scanner Live Session'), findsOneWidget);

        // Click Block 2: Completed Picks
        await tester.tap(find.text('Completed Picks'));
        await tester.pumpAndSettle();
        expect(ctrl.selectedTab, 2);
        expect(find.text('Completed Picks & GS1 Recall Audit Trail'), findsOneWidget);
        expect(find.text('RX-1000'), findsWidgets);

        // Click Block 3: Products / Hour
        await tester.tap(find.text('Products / Hour'));
        await tester.pumpAndSettle();
        expect(ctrl.selectedTab, 3);
        expect(find.text('Picking Productivity (Products / Hour)'), findsOneWidget);
        expect(find.text('Hourly Shift Throughput Breakdown'), findsOneWidget);

        // Click Block 4: Stock / Expiry
        await tester.tap(find.text('Stock / Expiry'));
        await tester.pumpAndSettle();
        expect(ctrl.selectedTab, 4);
        expect(find.textContaining('Medicine Stock & Expiry Tracking'), findsOneWidget);
        expect(find.text('EXPIRED'), findsOneWidget);
        expect(find.text('LOW STOCK'), findsOneWidget);

        // Click Block 0: Open Orders (return to queue)
        await tester.tap(find.text('Open Orders'));
        await tester.pumpAndSettle();
        expect(ctrl.selectedTab, 0);
        expect(find.text('Live Order Queue'), findsOneWidget);
      },
    );
  });
}
