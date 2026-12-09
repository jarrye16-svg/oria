import 'package:flutter/foundation.dart' show kIsWeb;

/// Endereço público da versão web do Oria.
///
/// No app instalado (Android/iOS) não existe uma URL de página, então links
/// de convite, de entrada na casa e de redefinição de senha apontam para a
/// versão web, que funciona em qualquer celular.
const String kOriaPublicWebUrl = 'https://oria.bravuni.dev/oria/';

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

/// Indica se [uri] aponta para o próprio Oria (a página atual ou a versão web pública).
bool isOriaLink(Uri uri) {
  final origin = uri.origin;
  return origin == appBaseUri().origin ||
      origin == Uri.parse(kOriaPublicWebUrl).origin ||
      origin == 'https://jarrye16-svg.github.io';
}
