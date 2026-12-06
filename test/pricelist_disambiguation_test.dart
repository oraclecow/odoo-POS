import 'package:flutter_test/flutter_test.dart';
import 'package:open_odoo_pos/data/services/odoo_client.dart';

void main() {
  group('PricelistPriceMap Disambiguation Unit Tests', () {
    test('Correctly separates variant product_id and product_tmpl_id without collisions', () {
      final map = PricelistPriceMap();

      // Simulate the exact collision scenario:
      // Product A (e.g. Buah Naga variant 4781) has template 4763 with Grab price 19,800.
      // Product B (e.g. CP Reduce Cholestrol template 4781) has Grab price 39,500.
      map.byTemplateId[4781] = 39500; // Template ID 4781
      map.byTemplateId[4763] = 19800; // Template ID 4763
      map.byProductId[4781] = 19800;  // Variant ID 4781

      // When querying Product A (variant 4781, template 4763):
      // It MUST match the variant price 19800, NOT the colliding template 4781's 39500!
      expect(map.getPrice(4781, 4763), 19800);

      // When querying Product B (variant 9999, template 4781):
      // It matches template 4781's 39500!
      expect(map.getPrice(9999, 4781), 39500);

      // Test fallback to template when variant has no explicit entry:
      expect(map.getPrice(5555, 4763), 19800);

      // Test non-existent product
      expect(map.getPrice(1111, 2222), isNull);
    });
  });
}
