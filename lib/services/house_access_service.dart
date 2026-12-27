import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/house_access.dart';
import 'supabase_service.dart';

class HouseAccessService {
  static const cacheTtl = Duration(days: 3);

  final SupabaseClient _client;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _clock;

  HouseAccessService({
    SupabaseClient? client,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? clock,
  })  : _client = client ?? supabase,
        _preferences = preferences ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  String _key(String houseId) => 'oria.houseAccess.$houseId';

  Future<HouseAccess> load(String houseId) async {
    try {
      final response = await withTimeout(
        _client.rpc('get_house_access', params: {'p_house_id': houseId}),
      );
      final row = response is List ? response.cast<dynamic>().first : response;
      if (row is! Map) throw const FormatException('Invalid house access');
      final access = HouseAccess.fromMap(Map<String, dynamic>.from(row));
      final prefs = await _preferences();
      await prefs.setString(
        _key(houseId),
        jsonEncode({
          'received_at': _clock().toUtc().toIso8601String(),
          'access': access.toCacheMap(),
        }),
      );
      return access;
    } catch (_) {
      final cached = await _readFreshCache(houseId);
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<HouseAccess?> _readFreshCache(String houseId) async {
    try {
      final value = (await _preferences()).getString(_key(houseId));
      return parseFreshCache(value, nowUtc: _clock().toUtc());
    } catch (_) {
      return null;
    }
  }

  static HouseAccess? parseFreshCache(String? value,
      {required DateTime nowUtc}) {
    if (value == null) return null;
    try {
      final cache = jsonDecode(value) as Map<String, dynamic>;
      final receivedAt = DateTime.parse(cache['received_at'] as String).toUtc();
      final age = nowUtc.toUtc().difference(receivedAt);
      if (age.isNegative || age > cacheTtl) return null;
      return HouseAccess.fromMap(
        Map<String, dynamic>.from(cache['access'] as Map),
      );
    } catch (_) {
      return null;
    }
  }
}
