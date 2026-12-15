import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

void main(List<String> args) {
  if (args.length != 1) {
    throw ArgumentError('Informe o diretório do build web.');
  }
  final output = args.single;
  final main = File('$output/main.dart.js');
  final bootstrap = File('$output/flutter_bootstrap.js');
  final index = File('$output/index.html');
  final js = bootstrap.readAsStringSync();
  final html = index.readAsStringSync();
  final mainReference = RegExp(r'"mainJsPath"\s*:\s*"main\.dart\.js"');
  final bootstrapReference = RegExp(r'src="flutter_bootstrap\.js(?:\?[^"]*)?"');
  if (mainReference.allMatches(js).length != 1 ||
      bootstrapReference.allMatches(html).length != 1) {
    throw StateError('Não consegui identificar os pontos de entrada do build.');
  }

  final mainBytes = main.readAsBytesSync();
  final mainId = sha256.convert(mainBytes).toString().substring(0, 16);
  final mainName = 'main.dart.$mainId.js';
  final versionedBootstrap = js.replaceFirst(
    mainReference,
    '"mainJsPath":"$mainName"',
  );
  // Hash the actual UTF-8 bytes used by both bootstrap files.
  final bootstrapId = sha256
      .convert(utf8.encode(versionedBootstrap))
      .toString()
      .substring(0, 16);
  final bootstrapName = 'flutter_bootstrap.$bootstrapId.js';

  File('$output/$mainName').writeAsBytesSync(mainBytes);
  bootstrap.writeAsStringSync(versionedBootstrap);
  File('$output/$bootstrapName').writeAsStringSync(versionedBootstrap);
  index.writeAsStringSync(
    html.replaceFirst(bootstrapReference, 'src="$bootstrapName"'),
  );
}
