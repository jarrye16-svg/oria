import 'dart:js_interop';

@JS('oriaPushRegister')
external JSPromise<JSString?> _register(JSString publicKey);

@JS('oriaPushUnregister')
external JSPromise<JSString?> _unregister();

const bool isSupported = true;

Future<String?> register(String publicKey) async =>
    (await _register(publicKey.toJS).toDart)?.toDart;

Future<String?> unregister() async => (await _unregister().toDart)?.toDart;
