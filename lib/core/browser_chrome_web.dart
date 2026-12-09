import 'dart:js_interop';
import 'dart:js_interop_unsafe';

void setBrowserChrome(String hex) {
  final fn = globalContext['oriaSetChrome'];
  if (fn == null || !fn.isA<JSFunction>()) return;
  (fn as JSFunction).callAsFunction(null, hex.toJS);
}
