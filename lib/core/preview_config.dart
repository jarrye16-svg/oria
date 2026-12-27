import 'dart:convert';

const isOriaPreview = bool.fromEnvironment('ORIA_PREVIEW');
const previewPath = '/oria-preview/';
const previewUrl = 'https://jarrye16-svg.github.io$previewPath';
const previewVersion = '0.11.0-beta.1';
const previewMockUrl = 'https://oria-preview.invalid';
const _productionRef = 'hrfsphtwslcjnpvcwdxl';

class PreviewConfig {
  const PreviewConfig({
    required this.mock,
    required this.url,
    required this.key,
    required this.projectRef,
  });

  const PreviewConfig.fromEnvironment()
      : mock = const bool.fromEnvironment('ORIA_PREVIEW_MOCK'),
        url = const String.fromEnvironment('SUPABASE_URL'),
        key = const String.fromEnvironment('SUPABASE_ANON_KEY'),
        projectRef = const String.fromEnvironment('ORIA_PREVIEW_PROJECT_REF');

  final bool mock;
  final String url;
  final String key;
  final String projectRef;

  bool get isAllowed {
    if (mock) return url.isEmpty && key.isEmpty && projectRef.isEmpty;
    if (!RegExp(r'^[a-z0-9]{20}$').hasMatch(projectRef) ||
        projectRef == _productionRef ||
        url != 'https://$projectRef.supabase.co') {
      return false;
    }
    if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(key)) return true;
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final claims = jsonDecode(utf8.decode(base64Url.decode(
        base64Url.normalize(parts[1]),
      )));
      return claims is Map &&
          claims['role'] == 'anon' &&
          claims['ref'] == projectRef;
    } on FormatException {
      return false;
    }
  }
}
