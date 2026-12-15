import 'package:flutter_test/flutter_test.dart';

import '../lib/core/app_links.dart';

void main() {
  test('links nativos usam o endereço público atual do Ovinci', () {
    expect(kOriaPublicWebUrl, 'https://oria.bravuni.dev/oria/');
    expect(appBaseUri().host, 'oria.bravuni.dev');
    expect(
      isOriaLink(Uri.parse('https://oria.bravuni.dev/oria/?invite=abc')),
      isTrue,
    );
  });
}
