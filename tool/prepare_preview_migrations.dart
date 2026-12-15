import 'dart:io';

bool isPreviewRef(String ref) =>
    RegExp(r'^[a-z0-9]{20}$').hasMatch(ref) && ref != 'hrfsphtwslcjnpvcwdxl';

void main(List<String> args) {
  if (args.length != 1 || !isPreviewRef(args.single)) {
    stderr.writeln('Informe somente a referência de um projeto de Preview.');
    exitCode = 1;
    return;
  }

  final migrations = Directory('supabase/migrations')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.sql'));
  const production = 'hrfsphtwslcjnpvcwdxl.supabase.co';
  final destination = '${args.single}.supabase.co';
  final review = <String, String>{};
  var replaced = 0;
  for (final migration in migrations) {
    final sql = migration.readAsStringSync();
    replaced += production.allMatches(sql).length;
    final isolated = sql.replaceAll(production, destination);
    if (isolated.contains('hrfsphtwslcjnpvcwdxl') ||
        isolated.contains('oria.bravuni.dev')) {
      throw StateError('Destino de produção ainda presente nas migrations.');
    }
    review[migration.uri.pathSegments.last] = isolated;
  }
  if (replaced != 3) {
    throw StateError('Destinos históricos mudaram. Revise a sequência.');
  }

  final build = Directory('build')..createSync();
  final package = build.createTempSync('oria-preview-db-');
  final output = Directory('${package.path}/supabase/migrations')
    ..createSync(recursive: true);
  for (final migration in review.entries) {
    File('${output.path}/${migration.key}').writeAsStringSync(migration.value);
  }
  stdout.writeln('${review.length} migrations para revisão em ${output.path}.');
  stdout.writeln(
      '$replaced destinos históricos substituídos. SQL não executado.');
}
