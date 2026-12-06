import 'dart:convert';
import 'dart:io';

Map<String, dynamic>? _cachedLocalConfig;

Map<String, dynamic> readLocalPosConfigSync() {
  if (_cachedLocalConfig != null) return _cachedLocalConfig!;
  for (final candidate in const ['pos_config.local.json', 'pos_config.json']) {
    try {
      final f = File(candidate);
      if (f.existsSync()) {
        final decoded = jsonDecode(f.readAsStringSync());
        if (decoded is Map<String, dynamic>) {
          _cachedLocalConfig = decoded;
          return decoded;
        }
      }
    } catch (_) {}
  }
  _cachedLocalConfig = const <String, dynamic>{};
  return _cachedLocalConfig!;
}
