import 'browser_chrome_stub.dart'
    if (dart.library.js_interop) 'browser_chrome_web.dart' as impl;

/// Tira o aviso "Carregando o Ovinci…" do index.html (só na web).
void hideStartupLoading() => impl.hideStartupLoading();

/// Ajusta a cor da barra do navegador (e da barra de status do iPhone, no
/// app salvo na tela de início) para [color]. Fora da web não faz nada.
void syncBrowserChrome(int color) {
  final rgb = color & 0xFFFFFF;
  impl.setBrowserChrome('#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}');
}
