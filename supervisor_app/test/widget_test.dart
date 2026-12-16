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

  group('MonitorScreen full monitoring tabs', () {
    testWidgets('renders Order Queue, Productivity Graph, Ongoing, Completed, and Stock tabs in Demo Mode', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ctrl = MonitorController(autoStartPolling: false);
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildSupervisorTheme(),
          home: MonitorScreen(controller: ctrl),
        ),
      );

      expect(find.text('PharmaPick Supervisor'), findsOneWidget);
      expect(find.text('Picking Productivity (Products / Hour)'), findsOneWidget);
      expect(find.text('Live Order Queue'), findsOneWidget);

      // Enable Demo Mode
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(find.textContaining('WRISTBAND SYNCED'), findsOneWidget);
      expect(find.text('RX-1001'), findsWidgets);

      // Switch to Completed & Audit tab
      await tester.tap(find.text('Completed & Audit Log'));
      await tester.pumpAndSettle();
      expect(find.text('Completed Picks & GS1 Recall Audit Trail'), findsOneWidget);
      expect(find.text('RX-1000'), findsWidgets);

      // Switch to Stock & Packing Bins tab
      await tester.tap(find.text('Stock & Packing Bins'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Medicine Stock & Expiry Tracking'), findsOneWidget);
      expect(find.text('EXPIRED'), findsOneWidget);
      expect(find.text('LOW STOCK'), findsOneWidget);
    });
  });
}
