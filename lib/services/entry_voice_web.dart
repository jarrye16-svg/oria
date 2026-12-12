import 'dart:js_interop';

@JS('oriaEntryVoiceAvailable')
external JSBoolean _available();

@JS('oriaListenForEntry')
external JSPromise<JSString> _listen();

@JS('oriaCancelEntryListening')
external void _cancel();

bool get voiceAvailable => _available().toDart;
Future<String> listenForEntry() async => (await _listen().toDart).toDart;
void cancelEntryListening() => _cancel();
