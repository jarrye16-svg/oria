import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';
import 'push_notification_web_stub.dart'
    if (dart.library.js_interop) 'push_notification_web.dart' as web_push;

class PushNotificationService {
  String? _publicKey;

  bool get isSupported => web_push.isSupported;

  Future<void> prepare() async {
    if (!isSupported || _publicKey != null) return;
    final response = await supabase.functions.invoke(
      'family-push',
      method: HttpMethod.get,
    );
    final data = response.data;
    if (data is! Map || data['publicKey'] is! String) {
      throw const PushNotificationException();
    }
    _publicKey = data['publicKey'] as String;
  }

  Future<void> enableForThisDevice() async {
    if (!isSupported) throw const PushNotificationException();
    await prepare();
    final raw = await web_push.register(_publicKey!);
    if (raw == null) throw const PushPermissionDeniedException();
    final subscription = jsonDecode(raw) as Map<String, dynamic>;
    await supabase.rpc(
      'save_push_subscription',
      params: {
        'p_endpoint': subscription['endpoint'],
        'p_p256dh': subscription['p256dh'],
        'p_auth_secret': subscription['auth'],
      },
    );
  }

  Future<void> disableForThisDevice() async {
    if (!isSupported) throw const PushNotificationException();
    final endpoint = await web_push.unregister();
    if (endpoint != null) {
      await supabase.rpc(
        'remove_push_subscription',
        params: {'p_endpoint': endpoint},
      );
    }
  }
}

class PushNotificationException implements Exception {
  const PushNotificationException();
}

class PushPermissionDeniedException implements Exception {
  const PushPermissionDeniedException();
}
