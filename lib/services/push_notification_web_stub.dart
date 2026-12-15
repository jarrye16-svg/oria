const bool isSupported = false;

Future<String> inspect() async => '{"permission":"unsupported"}';
Future<String> requestPermission() async => 'unsupported';
Future<String> register(String publicKey, String owner,
        {required bool renew}) async =>
    throw UnsupportedError('Web Push indisponível.');
Future<void> confirm(String owner, String id) async {}
Future<void> stop() async {}
Future<void> syncAccount(String? owner) async {}
