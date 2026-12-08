import 'dart:js_interop';
import 'dart:ui' show Color;

@JS('document')
external _Document get _document;

extension type _Document._(JSObject _) implements JSObject {
  external _Element? querySelector(String selectors);
  external _Element get documentElement;
}

extension type _Element._(JSObject _) implements JSObject {
  external void setAttribute(String name, String value);
}

/// Pinta a barra de status (iPhone/Android) e o fundo da página com a cor
/// do tema ativo do Oria, para não aparecer uma faixa clara no modo escuro.
void setBrowserThemeColor(Color color) {
  try {
    final rgb = color.toARGB32() & 0xFFFFFF;
    final hex = '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
    _document.querySelector('meta[name="theme-color"]')
        ?.setAttribute('content', hex);
    _document.documentElement.setAttribute('style', 'background-color:$hex');
  } catch (_) {
    // Sem efeito visual crítico: o app continua funcionando.
  }
}
