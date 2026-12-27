import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:oria/core/preview_config.dart';
import 'version_web_entrypoints.dart' as entrypoints;

const output = 'build/oria-preview';

Future<void> main(List<String> args) async {
  if (args.length != 1 || !{'--mock', '--staging'}.contains(args.single)) {
    stderr.writeln('Use dart tool/build_preview.dart --mock ou --staging.');
    exitCode = 1;
    return;
  }
  final mock = args.single == '--mock';
  final env = Platform.environment;
  final config = PreviewConfig(
    mock: mock,
    url: env['ORIA_PREVIEW_SUPABASE_URL'] ?? '',
    key: env['ORIA_PREVIEW_SUPABASE_PUBLIC_KEY'] ?? '',
    projectRef: env['ORIA_PREVIEW_PROJECT_REF'] ?? '',
  );
  if (!config.isAllowed) {
    stderr.writeln('Build bloqueado. Confira o projeto exclusivo do Preview.');
    exitCode = 1;
    return;
  }
  final commit = env['ORIA_PREVIEW_COMMIT'] ?? 'local';
  if (!RegExp(r'^(local|[0-9a-f]{7,40})$').hasMatch(commit)) {
    stderr.writeln('Identificação de commit inválida.');
    exitCode = 1;
    return;
  }
  if (!mock && !await _verifyPublicKey(config)) {
    stderr.writeln(
        'Build bloqueado. O Auth do Preview não confirmou a chave pública.');
    exitCode = 1;
    return;
  }

  final flutter = await Process.start(
    Platform.isWindows ? 'flutter.bat' : 'flutter',
    [
      'build',
      'web',
      '--release',
      '--no-pub',
      '--target',
      'lib/preview_main.dart',
      '--base-href',
      previewPath,
      '--output',
      output,
      '--pwa-strategy=none',
      '--no-web-resources-cdn',
      '--dart-define=ORIA_PREVIEW=true',
      '--dart-define=ORIA_PREVIEW_MOCK=$mock',
      '--dart-define=ORIA_PREVIEW_COMMIT=$commit',
      '--dart-define=ORIA_PREVIEW_PROJECT_REF=${config.projectRef}',
      '--dart-define=SUPABASE_URL=${config.url}',
      '--dart-define=SUPABASE_ANON_KEY=${config.key}',
    ],
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await flutter.exitCode;
  if (code != 0) {
    exitCode = code;
    return;
  }
  entrypoints.main([output]);
  final bundle = File('$output/main.dart.js');
  final markup = File('$output/index.html');
  final original = markup.readAsStringSync();
  final productionConnections = RegExp(
    r' https://[a-z0-9]+\.supabase\.co wss://[a-z0-9]+\.supabase\.co',
  );
  if (productionConnections.allMatches(original).length != 1) {
    throw StateError('CSP base inesperada.');
  }
  final connection =
      mock ? '' : ' ${config.url} wss://${Uri.parse(config.url).host}';
  final html = original
      .replaceFirst(productionConnections, connection)
      .replaceFirst('<title>Ovinci</title>', '<title>Ovinci Preview</title>')
      .replaceFirst('name="apple-mobile-web-app-title" content="Ovinci"',
          'name="apple-mobile-web-app-title" content="Ovinci Preview"')
      .replaceFirst(
          '</body>', '<script src="preview-register.js"></script>\n</body>');
  markup.writeAsStringSync(html);
  File('$output/404.html').writeAsStringSync(html);
  final manifest = File('$output/manifest.json');
  final fields =
      jsonDecode(manifest.readAsStringSync()) as Map<String, dynamic>;
  fields.addAll({
    'id': previewPath,
    'scope': previewPath,
    'start_url': previewPath,
    'name': 'Ovinci Preview',
    'short_name': 'Ovinci Preview',
    'description': 'Ambiente de homologação do Ovinci',
  });
  manifest.writeAsStringSync(jsonEncode(fields));

  // Supabase sessions have an explicit namespace in the Preview entrypoint.
  // The Push API also needs separate browser storage on a shared Pages origin.
  for (final relative in ['oria_push.js', 'push/push-sw.js']) {
    final file = File('$output/$relative');
    final content = file
        .readAsStringSync()
        .replaceAll('oria-push-device-consent-v1',
            'oria-preview-push-device-consent-v1')
        .replaceAll('oria.webPush.device.v1', 'oria.preview.webPush.device.v1');
    file.writeAsStringSync(content);
  }

  final codeId =
      sha256.convert(bundle.readAsBytesSync()).toString().substring(0, 16);
  final bootstrap = RegExp(r'src="(flutter_bootstrap\.[a-f0-9]+\.js)"')
      .firstMatch(html)
      ?.group(1);
  if (bootstrap == null) throw StateError('Bootstrap versionado ausente.');
  final worker = File('tool/preview-worker.js')
      .readAsStringSync()
      .replaceFirst('__PREVIEW_CACHE__', 'oria-preview-$codeId')
      .replaceFirst('__PREVIEW_BOOTSTRAP__', bootstrap);
  File('$output/preview-worker.js').writeAsStringSync(worker);
  File('$output/preview-register.js').writeAsStringSync(
      "if ('serviceWorker' in navigator) {\n"
      "  navigator.serviceWorker.register('preview-worker.js', {scope: './'}).catch(() => {});\n"
      "}\n");
  File('$output/.nojekyll').createSync();
  File('$output/preview-info.json').writeAsStringSync(jsonEncode({
    'environment': 'preview',
    'version': previewVersion,
    'commit': commit,
    'data': mock ? 'mock' : 'staging',
  }));
  final frontend = bundle.readAsStringSync();
  final destinations = RegExp(
      r'(https?|wss?)://(oria\.bravuni\.dev|hrfsphtwslcjnpvcwdxl\.supabase\.co)');
  if (destinations.hasMatch(frontend) ||
      destinations.hasMatch(html) ||
      !html.contains('<base href="$previewPath">') ||
      (!mock &&
          (!frontend.contains(config.url) || !frontend.contains(config.key)))) {
    throw StateError('Artefato reprovado na validação de isolamento.');
  }
  stdout.writeln('Ovinci Preview $previewVersion validado em $output.');
}

Future<bool> _verifyPublicKey(PreviewConfig config) async {
  const timeout = Duration(seconds: 10);
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final uri = Uri.parse(config.url).replace(path: '/auth/v1/settings');
    final request = await client.getUrl(uri).timeout(timeout);
    request.followRedirects = false;
    request.headers.set('apikey', config.key);
    final response = await request.close().timeout(timeout);
    return response.statusCode == HttpStatus.ok;
  } on Exception {
    return false;
  } finally {
    client.close(force: true);
  }
}
