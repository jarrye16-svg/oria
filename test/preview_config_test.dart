import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/preview_config.dart';

const production = 'hrfsphtwslcjnpvcwdxl';
const staging = 'abcdefghijklmnopqrst';

String token(String role, String ref) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({
        'role': role,
        'ref': ref,
      })))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

PreviewConfig target(String url, String key, String ref) =>
    PreviewConfig(mock: false, url: url, key: key, projectRef: ref);

void main() {
  test('blocks the production project regardless of key', () {
    const key = 'sb_publishable_preview_fixture';
    expect(target('https://$production.supabase.co', key, production).isAllowed,
        isFalse);
    expect(target('https://$production.supabase.co', key, staging).isAllowed,
        isFalse);
  });

  test('binds a hosted preview to its exact HTTPS project origin', () {
    const key = 'sb_publishable_preview_fixture';
    expect(
        target('https://$staging.supabase.co', key, staging).isAllowed, isTrue);
    for (final url in [
      'http://$staging.supabase.co',
      'https://$staging.supabase.co.evil.example',
      'https://$staging.supabase.co/auth',
      'https://$staging.supabase.co?redirect=1',
    ]) {
      expect(target(url, key, staging).isAllowed, isFalse);
    }
  });

  test('rejects privileged keys and legacy keys from another project', () {
    final url = 'https://$staging.supabase.co';
    expect(target(url, 'sb_secret_fixture', staging).isAllowed, isFalse);
    expect(target(url, token('service_role', staging), staging).isAllowed,
        isFalse);
    expect(target(url, token('anon', production), staging).isAllowed, isFalse);
    expect(target(url, token('anon', staging), staging).isAllowed, isTrue);
  });

  test('the local demonstration declines any backend credentials', () {
    expect(
        const PreviewConfig(mock: true, url: '', key: '', projectRef: '')
            .isAllowed,
        isTrue);
    expect(
        const PreviewConfig(
                mock: true, url: '', key: 'unexpected', projectRef: '')
            .isAllowed,
        isFalse);
  });
}
