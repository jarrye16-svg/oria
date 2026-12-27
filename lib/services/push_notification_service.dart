import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';
import 'push_notification_web_stub.dart'
    if (dart.library.js_interop) 'push_notification_web.dart' as web_push;

class PushNotificationService {
  static const attentionSupported =
      bool.fromEnvironment('ORIA_ENABLE_ATTENTION_PUSH');
  static const _mockPreview = bool.fromEnvironment('ORIA_PREVIEW_MOCK');

  Future<Set<String>> getAttentionTypes(String houseId, String userId) async {
    final row = await withTimeout(supabase
        .from('house_attention_preferences')
        .select('types')
        .eq('house_id', houseId)
        .eq('user_id', userId)
        .maybeSingle());
    return (row?['types'] as List? ?? const []).whereType<String>().toSet();
  }

  Future<void> setAttentionTypes(
      String houseId, String userId, Set<String> types) async {
    await withTimeout(supabase.from('house_attention_preferences').upsert({
      'house_id': houseId,
      'user_id': userId,
      'types': types.toList(),
    }));
  }

  String? _publicKey;

  bool get isSupported => !_mockPreview && web_push.isSupported;

  Future<void> prepare() async {
    if (!isSupported || _publicKey != null) return;
    final response = await withTimeout(supabase.functions.invoke(
      'family-push',
      method: HttpMethod.get,
    ));
    final data = response.data;
    if (data is! Map || data['publicKey'] is! String) {
      throw const PushNotificationException();
    }
    _publicKey = data['publicKey'] as String;
  }

  Future<PushDeviceStatus> readState() async {
    if (!isSupported) return PushDeviceStatus.unsupported;
    try {
      final device = await _inspect();
      switch (device['permission']) {
        case 'installRequired':
          return PushDeviceStatus.installRequired;
        case 'unsupported':
          return PushDeviceStatus.unsupported;
      }
      final owner = supabase.auth.currentUser?.id;
      final id = device['installationId'];
      if (owner != null && device['owner'] == owner && id is String) {
        final allowed = device['permission'] == 'granted';
        if (device['enabled'] == true && allowed) {
          final endpoint = device['endpoint'];
          if (endpoint is String &&
              device['confirmed'] == true &&
              await _hasRegistration(id, endpoint))
            return PushDeviceStatus.active;
          await _register(owner,
              renew: endpoint is String && device['confirmed'] == true);
          return PushDeviceStatus.active;
        }
        // Retry a failed opt-out or clean up a revoked permission on next open.
        if (await _hasRegistration(id, null)) await _remove(id);
      }
      return device['permission'] == 'denied'
          ? PushDeviceStatus.blocked
          : PushDeviceStatus.inactive;
    } catch (_) {
      return PushDeviceStatus.error;
    }
  }

  Future<Map<String, dynamic>> _inspect() async =>
      jsonDecode(await withTimeout(web_push.inspect())) as Map<String, dynamic>;

  Future<bool> _hasRegistration(String id, String? endpoint) async =>
      await withTimeout(supabase.rpc('get_push_device_state', params: {
        'p_installation_id': id,
        'p_endpoint': endpoint,
      })) ==
      true;

  Future<void> _remove(String id) => withTimeout(
      supabase.rpc('remove_push_device', params: {'p_installation_id': id}));

  Future<void> enableForThisDevice() async {
    final owner = supabase.auth.currentUser?.id;
    if (!isSupported || owner == null) throw const PushNotificationException();
    // Safari requires the permission request to begin in the tap handler.
    final permission = await web_push.requestPermission();
    if (permission != 'granted') throw const PushPermissionDeniedException();
    await _register(owner);
  }

  Future<void> _register(String owner, {bool renew = false}) async {
    await prepare();
    if (supabase.auth.currentUser?.id != owner)
      throw const PushNotificationException();
    final raw =
        await withTimeout(web_push.register(_publicKey!, owner, renew: renew));
    final subscription = jsonDecode(raw) as Map<String, dynamic>;
    final id = subscription['installationId'] as String;
    if (supabase.auth.currentUser?.id != owner)
      throw const PushNotificationException();
    await withTimeout(supabase.rpc('register_push_device', params: {
      'p_installation_id': id,
      'p_endpoint': subscription['endpoint'],
      'p_p256dh': subscription['p256dh'],
      'p_auth_secret': subscription['auth'],
    }));
    if (supabase.auth.currentUser?.id != owner) {
      await web_push.syncAccount(supabase.auth.currentUser?.id);
      throw const PushNotificationException();
    }
    try {
      await withTimeout(web_push.confirm(owner, id));
    } catch (_) {
      if (supabase.auth.currentUser?.id == owner) await _remove(id);
      rethrow;
    }
    if (supabase.auth.currentUser?.id != owner) {
      await web_push.syncAccount(supabase.auth.currentUser?.id);
      throw const PushNotificationException();
    }
  }

  Future<void> disableForThisDevice() async {
    if (!isSupported) return;
    final device = await _inspect();
    final owner = supabase.auth.currentUser?.id;
    final id = device['installationId'];
    try {
      await withTimeout(web_push.stop());
    } finally {
      if (owner != null &&
          supabase.auth.currentUser?.id == owner &&
          device['owner'] == owner &&
          id is String) await _remove(id);
    }
  }

  static Future<void> syncAccount(String? owner) async {
    try {
      if (!_mockPreview && web_push.isSupported) {
        await withTimeout(web_push.syncAccount(owner));
      }
    } catch (_) {
      // A storage failure does not prevent authentication.
    }
  }
}

enum PushDeviceStatus {
  inactive,
  active,
  blocked,
  unsupported,
  installRequired,
  error
}

class PushNotificationException implements Exception {
  const PushNotificationException();
}

class PushPermissionDeniedException implements Exception {
  const PushPermissionDeniedException();
}
