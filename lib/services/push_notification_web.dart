import 'dart:js_interop';

@JS('oriaPushInspect')
external JSPromise<JSString> _inspect();

@JS('oriaPushRequestPermission')
external JSPromise<JSString> _permission();

@JS('oriaPushRegister')
external JSPromise<JSString> _register(
    JSString publicKey, JSString owner, JSBoolean renew);

@JS('oriaPushConfirm')
external JSPromise<JSBoolean> _confirm(JSString owner, JSString id);

@JS('oriaPushStop')
external JSPromise<JSBoolean> _stop();

@JS('oriaPushSyncAccount')
external JSPromise<JSBoolean> _syncAccount(JSString? owner);

const bool isSupported = true;

Future<String> inspect() async => (await _inspect().toDart).toDart;
Future<String> requestPermission() async => (await _permission().toDart).toDart;
Future<String> register(String publicKey, String owner,
        {required bool renew}) async =>
    (await _register(publicKey.toJS, owner.toJS, renew.toJS).toDart).toDart;
Future<void> confirm(String owner, String id) async {
  await _confirm(owner.toJS, id.toJS).toDart;
}

Future<void> stop() async {
  await _stop().toDart;
}

Future<void> syncAccount(String? owner) async {
  await _syncAccount(owner?.toJS).toDart;
}
