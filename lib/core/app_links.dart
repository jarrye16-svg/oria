import 'package:flutter/foundation.dart' show kIsWeb;

import 'preview_config.dart';

/// Endereço público da versão web do Ovinci.
///
/// No app instalado (Android/iOS) não existe uma URL de página, então links
/// de convite, de entrada na casa e de redefinição de senha apontam para a
/// versão web, que funciona em qualquer celular.
const String kOriaPublicWebUrl =
    isOriaPreview ? previewUrl : 'https://ovinci.bravuni.dev/oria/';

/// Endereço anterior. Convites já enviados com ele continuam válidos.
const String kLegacyPublicWebUrl = 'https://oria.bravuni.dev/oria/';

/// Base usada para montar links compartilháveis.
///
/// Na web, usa o endereço atual da página. Fora dela, usa [kOriaPublicWebUrl].
Uri appBaseUri() {
  final base = Uri.base;
  if (kIsWeb && (base.scheme == 'http' || base.scheme == 'https')) {
    return base;
  }
  return Uri.parse(kOriaPublicWebUrl);
}

/// Indica se [uri] aponta para o próprio Ovinci (a página atual ou a versão web pública).
bool isOriaLink(Uri uri) {
  if (!uri.hasAuthority || !{'http', 'https'}.contains(uri.scheme))
    return false;
  if (isOriaPreview) {
    return uri.origin == appBaseUri().origin &&
        uri.path.startsWith(previewPath);
  }
  final origin = uri.origin;
  return origin == appBaseUri().origin ||
      origin == Uri.parse(kOriaPublicWebUrl).origin ||
      origin == Uri.parse(kLegacyPublicWebUrl).origin;
}
