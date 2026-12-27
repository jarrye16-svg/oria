import 'package:flutter/foundation.dart' show kIsWeb;

import 'app_links.dart';

/// Data da versão dos Termos e da Política aceitos no cadastro. Atualize aqui
/// e no topo de web/termos.html e web/privacidade.html quando o texto mudar.
const String legalVersion = '2026-12-27';

const String legalContactEmail = 'jarrye16@gmail.com';

const String _appPath = '/oria/';

/// Na web, usa a mesma origem da página; no app instalado, a versão pública.
Uri _legalPage(String file) {
  final base = appBaseUri();
  if (kIsWeb && base.path.startsWith(_appPath)) {
    return Uri.parse('${base.origin}$_appPath$file');
  }
  return Uri.parse(kOriaPublicWebUrl).resolve(file);
}

Uri get privacyPolicyUri => _legalPage('privacidade.html');
Uri get termsUri => _legalPage('termos.html');
Uri get legalContactUri => Uri(scheme: 'mailto', path: legalContactEmail);
