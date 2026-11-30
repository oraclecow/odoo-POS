import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:open_odoo_pos/data/models/customer.dart';
import 'package:open_odoo_pos/data/models/juice_product.dart';
import 'package:open_odoo_pos/data/models/modifier.dart';
import 'package:open_odoo_pos/data/models/order.dart';
import 'package:open_odoo_pos/data/repositories/juice_pos_repository.dart';
import 'package:open_odoo_pos/data/services/odoo_client.dart';
import 'package:open_odoo_pos/logic/pos_controller.dart';
import 'package:open_odoo_pos/ui/widgets/customer_keypad_dialog.dart';

class MockPosRepository extends JuicePosRepository {
  final List<JuiceProduct> _testProducts;
  MockPosRepository(this._testProducts);

  @override
  List<JuiceProduct> getProducts() => _testProducts;

  @override
  List<String> getCategories() => ['Arawali Store', 'Point Reward'];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleProducts = [
    const JuiceProduct(
      id: 101,
      name: 'MINYAK GORENG SANIA 2L',
      price: 38500,
      category: 'Arawali Store',
      stock: 50,
    ),
    const JuiceProduct(
      id: 102,
      name: 'INDOMIE GORENG KELAPA',
      price: 3500,
      category: 'Arawali Store',
      stock: 120,
    ),
    const JuiceProduct(
      id: 103,
      name: 'CITINOVA GELAS PINOT BW',
      price: 0,
      category: 'Point Reward',
      stock: 2,
      requiredPoints: 450,
      isPointReward: true,
    ),
    const JuiceProduct(
      id: 104,
      name: 'YAMAKAMA BLENDER 6 PISAU',
      price: 0,
      category: 'Point Reward',
      stock: 1,
      requiredPoints: 1050,
      isPointReward: true,
    ),
    const JuiceProduct(
      id: 105,
      name: 'TD ULTRA GRILL PAN 32 CM',
      price: 0,
      category: 'Point Reward',
      stock: 0, // Out of stock
      requiredPoints: 300,
      isPointReward: true,
    ),
  ];

  group('Point Reward Feature Unit Tests', () {
    late PosController controller;
    late MockPosRepository repository;

    setUp(() {
      repository = MockPosRepository(sampleProducts);
      controller = PosController(repository);
      controller.setProductsForTesting(sampleProducts);
    });

    test('Normal catalog view (Semua & Arawali Store) excludes Point Reward items', () {
      controller.selectCategory('Arawali Store');
      final arawaliProds = controller.filteredProducts;
      expect(arawaliProds.any((p) => p.category == 'Point Reward'), isFalse);
      expect(arawaliProds.length, 2);

      controller.selectCategory('Semua');
      final semuaProds = controller.filteredProducts;
      expect(semuaProds.any((p) => p.category == 'Point Reward'), isFalse);
      expect(semuaProds.length, 2);
    });

    test('addRewardItem adds item with price Rp 0 and tracks redeemed points', () {
      final rewardGelas = sampleProducts[2];
      const member = Customer(id: 1, name: 'Budi', phone: '0812', points: 1000);
      controller.setCustomer(member);

      controller.addRewardItem(rewardGelas, 450, 1);

      expect(controller.cartItems.length, 1);
      final item = controller.cartItems.first;
      expect(item.product.name, 'CITINOVA GELAS PINOT BW');
      expect(item.isRewardItem, isTrue);
      expect(item.rewardPoints, 450);
      expect(item.lineTotal, 0); // Customer is not charged cash for the reward
      expect(controller.subtotal, 0);
      expect(controller.total, 0);
      expect(controller.redeemedPoints, 450);
      expect(controller.pointsDiscount, 0); // No double cash discount against groceries
    });

    test('Mixed cart: reward item + regular grocery items does not deduct points as cash discount', () {
      final rewardGelas = sampleProducts[2];
      final groceryMinyak = sampleProducts[0];
      const member = Customer(id: 1, name: 'Budi', phone: '0812', points: 1000);
      controller.setCustomer(member);

      controller.addProductDirectly(groceryMinyak, 1);
      controller.addRewardItem(rewardGelas, 450, 1);

      expect(controller.cartItems.length, 2);
      expect(controller.subtotal, 38500);
      expect(controller.total, 38500); // Only pay for the grocery item
      expect(controller.redeemedPoints, 450);
      expect(controller.pointsDiscount, 0);
    });

    test('Removing reward item from cart automatically resets redeemed points', () {
      final rewardGelas = sampleProducts[2];
      const member = Customer(id: 1, name: 'Budi', phone: '0812', points: 1000);
      controller.setCustomer(member);

      controller.addRewardItem(rewardGelas, 450, 1);
      expect(controller.redeemedPoints, 450);

      final lineId = controller.cartItems.first.lineId;
      controller.removeItem(lineId);

      expect(controller.cartItems.isEmpty, isTrue);
      expect(controller.redeemedPoints, 0);
    });
  });

  group('CustomerKeypadDialog Point Reward Menu Widget Tests', () {
    late MockPosRepository repository;
    late PosController controller;

    setUp(() {
      repository = MockPosRepository(sampleProducts);
      controller = PosController(repository);
      controller.setProductsForTesting(sampleProducts);
    });

    testWidgets('Tukar Poin menu ONLY displays Point Reward items, never regular groceries', (tester) async {
      const member = Customer(id: 1, name: 'Ibu Ratna', phone: '081987654321', points: 800);
      controller.setCustomer(member);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerKeypadDialog(
              repository: repository,
              posController: controller,
              currentCustomer: member,
              onCustomerSelected: (c) => controller.setCustomer(c),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tukar Poin Tab
      final pointTabFinder = find.textContaining('Tukar Poin');
      expect(pointTabFinder, findsOneWidget);
      await tester.tap(pointTabFinder);
      await tester.pumpAndSettle();

      // Verify header card shows member balance
      expect(find.text('Member: Ibu Ratna'), findsOneWidget);
      expect(find.text('Sisa: 800 Pts'), findsOneWidget);

      // Verify ONLY Point Reward products appear in list
      expect(find.text('CITINOVA GELAS PINOT BW'), findsOneWidget);
      expect(find.text('YAMAKAMA BLENDER 6 PISAU'), findsOneWidget);
      expect(find.text('TD ULTRA GRILL PAN 32 CM'), findsOneWidget);

      // Verify regular grocery products are NOT present in Tukar Poin catalog
      expect(find.text('MINYAK GORENG SANIA 2L'), findsNothing);
      expect(find.text('INDOMIE GORENG KELAPA'), findsNothing);

      // Verify point costs are displayed accurately (e.g. 450 Pts, not Rp 0)
      expect(find.text('450 Pts'), findsOneWidget);
      expect(find.text('1050 Pts'), findsOneWidget);
      expect(find.text('300 Pts'), findsOneWidget);

      // Verify affordability buttons:
      // Ibu Ratna has 800 pts:
      // - Gelas (450 Pts, in stock): Can afford -> 'Tukar Hadiah'
      // - Blender (1050 Pts, in stock): Poin kurang -> 'Poin Kurang' (disabled)
      // - Grill Pan (300 Pts, stock 0): Out of stock -> 'Habis' (disabled)
      expect(find.text('Tukar Hadiah'), findsOneWidget);
      expect(find.text('Poin Kurang'), findsOneWidget);
      expect(find.text('Habis'), findsOneWidget);

      // Tap Tukar Hadiah on Gelas
      await tester.tap(find.text('Tukar Hadiah'));
      await tester.pumpAndSettle();

      // Verify item was added to cart
      expect(controller.cartItems.length, 1);
      expect(controller.cartItems.first.product.name, 'CITINOVA GELAS PINOT BW');
      expect(controller.redeemedPoints, 450);

      // Remaining balance card should immediately update to (800 - 450 = 350)
      expect(find.text('Sisa: 350 Pts'), findsOneWidget);
    });
  });

  group('OdooClient Whole-Integer Loyalty Points Accrual & Card Auto-Creation Tests', () {
    test('submitPosOrder adds whole-integer earned points (1 pt / Rp 25.000) and logs loyalty.history', () async {
      final recordedWrites = <Map<String, dynamic>>[];
      final recordedCreates = <Map<String, dynamic>>[];

      final mockHttp = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final params = body['params'] as Map<String, dynamic>;
        final service = params['service'];
        final method = params['method'];
        final args = params['args'] as List<dynamic>;

        if (service == 'common' && method == 'authenticate') {
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': 36}), 200);
        }

        final model = args[3] as String;
        final ormMethod = args[4] as String;
        final ormArgs = args[5] as List<dynamic>;

        if (model == 'pos.session' && ormMethod == 'search_read') {
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'result': [
                {'id': 466, 'name': 'arawali/00325', 'state': 'opened'}
              ]
            }),
            200,
          );
        }
        if (model == 'pos.config' && ormMethod == 'read') {
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'result': [
                {
                  'id': 2,
                  'payment_method_ids': [1]
                }
              ]
            }),
            200,
          );
        }
        if (model == 'pos.payment.method' && ormMethod == 'read') {
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'result': [
                {'id': 1, 'name': 'Cash', 'is_cash_count': true, 'type': 'cash'}
              ]
            }),
            200,
          );
        }
        if (model == 'pos.order' && ormMethod == 'sync_from_ui') {
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'result': {
                'pos.order': [
                  {'id': 16500, 'name': 'arawali - 007400', 'pos_reference': '260-2-007400'}
                ]
              }
            }),
            200,
          );
        }
        if (model == 'loyalty.card' && ormMethod == 'search_read') {
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'result': [
                {'id': 543, 'points': 100.0}
              ]
            }),
            200,
          );
        }
        if (model == 'loyalty.card' && ormMethod == 'write') {
          recordedWrites.add({'ids': ormArgs[0], 'vals': ormArgs[1]});
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': true}), 200);
        }
        if (model == 'loyalty.history' && ormMethod == 'create') {
          recordedCreates.add({'model': model, 'vals': ormArgs[0]});
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': 5001}), 200);
        }
        return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': []}), 200);
      });

      final client = OdooClient(httpClient: mockHttp);
      final cart = [
        CartItem(
          lineId: 'l1',
          product: sampleProducts[0],
          modifiers: const SelectedModifiers(),
          quantity: 2, // 2 x 38,500 = Rp 77,000 -> floor(77000 / 25000) = 3 points
        ),
      ];

      await client.submitPosOrder(
        items: cart,
        totalAmount: 77000,
        paidAmount: 80000,
        changeAmount: 3000,
        paymentMethodName: 'Cash',
        partnerId: 806,
      );

      expect(recordedWrites.length, 1);
      expect(recordedWrites.first['ids'], [543]);
      // 100 existing + 3 earned = 103.0 whole integer points
      expect(recordedWrites.first['vals']['points'], 103.0);

      expect(recordedCreates.length, 1);
      expect(recordedCreates.first['vals']['card_id'], 543);
      expect(recordedCreates.first['vals']['issued'], 3.0);
      expect(recordedCreates.first['vals']['used'], 0.0);
      expect(recordedCreates.first['vals']['order_id'], 16500);
    });

    test('createCustomer automatically creates a loyalty.card in Program 3', () async {
      final createdRecords = <Map<String, dynamic>>[];

      final mockHttp = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final params = body['params'] as Map<String, dynamic>;
        final service = params['service'];
        final method = params['method'];
        final args = params['args'] as List<dynamic>;

        if (service == 'common' && method == 'authenticate') {
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': 36}), 200);
        }

        final model = args[3] as String;
        final ormMethod = args[4] as String;
        final ormArgs = args[5] as List<dynamic>;

        if (model == 'res.partner' && ormMethod == 'create') {
          createdRecords.add({'model': model, 'vals': ormArgs[0]});
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': 6500}), 200);
        }
        if (model == 'loyalty.card' && ormMethod == 'create') {
          createdRecords.add({'model': model, 'vals': ormArgs[0]});
          return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': 2200}), 200);
        }
        return http.Response(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': []}), 200);
      });

      final client = OdooClient(httpClient: mockHttp);
      final cust = await client.createCustomer(name: 'Siti Baru', phone: '08123456789');

      expect(cust.id, 6500);
      expect(createdRecords.length, 2);
      expect(createdRecords[0]['model'], 'res.partner');
      expect(createdRecords[1]['model'], 'loyalty.card');
      expect(createdRecords[1]['vals']['program_id'], 3);
      expect(createdRecords[1]['vals']['partner_id'], 6500);
      expect(createdRecords[1]['vals']['points'], 0.0);
    });
  });
}
