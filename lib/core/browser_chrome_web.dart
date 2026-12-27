import 'dart:js_interop';
import 'dart:js_interop_unsafe';

void hideStartupLoading() {
  final fn = globalContext['oriaHideLoading'];
  if (fn == null || !fn.isA<JSFunction>()) return;
  (fn as JSFunction).callAsFunction(null);
}

void setBrowserChrome(String hex) {
  final fn = globalContext['oriaSetChrome'];
  if (fn == null || !fn.isA<JSFunction>()) return;
  (fn as JSFunction).callAsFunction(null, hex.toJS);
}
