import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_odoo_pos/core/config/cash_flow_preset_manager.dart';
import 'package:open_odoo_pos/ui/widgets/cash_flow_settings_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CashFlowPresetManager & Settings Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Loads default FnB vs Retail reasons and nominals', () async {
      final retailReasons = await CashFlowPresetManager.getActiveReasons(isFnb: false);
      final retailAmounts = await CashFlowPresetManager.getActiveAmounts(isFnb: false);

      expect(retailReasons, contains('Top up Kas Kecil'));
      expect(retailReasons, contains('Setoran'));
      expect(retailReasons, contains('Operasional'));
      expect(retailReasons, isNot(contains('Es Batu')));
      expect(retailAmounts, equals([50000, 100000]));

      final fnbReasons = await CashFlowPresetManager.getActiveReasons(isFnb: true);
      final fnbAmounts = await CashFlowPresetManager.getActiveAmounts(isFnb: true);

      expect(fnbReasons, contains('Es Batu'));
      expect(fnbReasons, contains('Beli Galon Air'));
      expect(fnbReasons, contains('Beli Plastik/Cup'));
      expect(fnbAmounts, equals([10000, 20000, 50000, 100000]));
    });

    test('Saves custom tagged reasons and nominals to SharedPreferences', () async {
      await CashFlowPresetManager.saveSettings(
        reasons: ['Operasional', 'Es Batu', 'Top up Kas Kecil'],
        amounts: [20000, 50000],
      );

      final reasons = await CashFlowPresetManager.getActiveReasons(isFnb: false);
      final amounts = await CashFlowPresetManager.getActiveAmounts(isFnb: false);

      expect(reasons, equals(['Operasional', 'Es Batu', 'Top up Kas Kecil']));
      expect(amounts, equals([20000, 50000]));
    });

    testWidgets('Renders CashFlowSettingsDialog with checkboxes and quick templates', (tester) async {
      tester.view.physicalSize = const Size(1340, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CashFlowSettingsDialog(isFnb: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PENGATURAN CASH IN / OUT'), findsOneWidget);
      expect(find.text('Es Batu'), findsOneWidget);
      expect(find.text('Beli Galon Air'), findsOneWidget);
      expect(find.text('Beli Plastik/Cup'), findsOneWidget);
      expect(find.text('+10.000'), findsOneWidget);
      expect(find.text('+20.000'), findsOneWidget);

      // Tap Preset Retail chip
      await tester.tap(find.text('Preset Retail (Arawali)'));
      await tester.pumpAndSettle();

      // Tap Save
      await tester.tap(find.text('Simpan Pengaturan'));
      await tester.pumpAndSettle();

      final savedReasons = await CashFlowPresetManager.getActiveReasons();
      expect(savedReasons, equals(['Top up Kas Kecil', 'Setoran', 'Operasional']));
    });
  });
}
