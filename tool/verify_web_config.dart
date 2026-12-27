import 'dart:convert';
import 'dart:io';

Never fail(String reason) {
  stderr.writeln(reason);
  exit(1);
}

bool isPublicKey(String key) {
  if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(key)) return true;
  final parts = key.split('.');
  if (parts.length != 3 || !parts.every(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch)) {
    return false;
  }
  try {
    final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
    return claims is Map && claims['role'] == 'anon';
  } on FormatException {
    return false;
  }
}

void main(List<String> args) {
  if (args.length > 1) fail('Informe no máximo o caminho do bundle web.');

  final url = Platform.environment['SUPABASE_URL'] ?? '';
  final key = Platform.environment['SUPABASE_ANON_KEY'] ?? '';
  if (url.trim().isEmpty || key.trim().isEmpty) {
    fail('Build interrompido: defina SUPABASE_URL e SUPABASE_ANON_KEY.');
  }
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      !RegExp(r'^https://[A-Za-z0-9.-]+(?::\d+)?/?$').hasMatch(url)) {
    fail('SUPABASE_URL precisa ser uma origem HTTPS válida.');
  }
  if (!isPublicKey(key)) {
    fail('SUPABASE_ANON_KEY precisa ser uma chave publicável ou anon.');
  }
  if (args.isNotEmpty) {
    final file = File(args.single);
    if (!file.existsSync()) fail('Bundle web ausente.');
    final bundle = file.readAsStringSync();
    if (!bundle.contains(url) || !bundle.contains(key)) {
      fail(
          'Publicação interrompida: configuração pública ausente no bundle web.');
    }
  }
}
