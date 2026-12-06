import 'package:shared_preferences/shared_preferences.dart';

/// Central manager for Quick Reasons and Quick Nominals in Cash In / Cash Out dialog.
/// Supports tagging options via checkboxes in Admin Settings and defaults according to business mode.
class CashFlowPresetManager {
  static const List<String> masterReasons = [
    'Top up Kas Kecil',
    'Setoran',
    'Operasional',
    'Es Batu',
    'Beli Galon Air',
    'Beli Plastik/Cup',
  ];

  static const List<int> masterAmounts = [
    10000,
    20000,
    50000,
    100000,
  ];

  static const List<String> defaultRetailReasons = [
    'Top up Kas Kecil',
    'Setoran',
    'Operasional',
  ];

  static const List<int> defaultRetailAmounts = [
    50000,
    100000,
  ];

  static const List<String> defaultFnbReasons = [
    'Operasional',
    'Es Batu',
    'Beli Galon Air',
    'Beli Plastik/Cup',
  ];

  static const List<int> defaultFnbAmounts = [
    10000,
    20000,
    50000,
    100000,
  ];

  static Future<List<String>> getActiveReasons({bool isFnb = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('active_cash_reasons');
      if (saved != null && saved.isNotEmpty) {
        return saved;
      }
    } catch (_) {}
    return isFnb ? List.from(defaultFnbReasons) : List.from(defaultRetailReasons);
  }

  static Future<List<int>> getActiveAmounts({bool isFnb = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('active_cash_amounts');
      if (saved != null && saved.isNotEmpty) {
        final parsed = saved.map((e) => int.tryParse(e) ?? 0).where((e) => e > 0).toList();
        if (parsed.isNotEmpty) return parsed;
      }
    } catch (_) {}
    return isFnb ? List.from(defaultFnbAmounts) : List.from(defaultRetailAmounts);
  }

  static Future<void> saveSettings({
    required List<String> reasons,
    required List<int> amounts,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('active_cash_reasons', reasons);
      await prefs.setStringList('active_cash_amounts', amounts.map((e) => e.toString()).toList());
    } catch (_) {}
  }
}
