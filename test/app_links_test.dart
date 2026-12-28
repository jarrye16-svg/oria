import 'package:flutter_test/flutter_test.dart';

import '../lib/core/app_links.dart';

void main() {
  test('links nativos usam o endereço público atual do Ovinci', () {
    expect(kOriaPublicWebUrl, 'https://ovinci.bravuni.dev/oria/');
    expect(appBaseUri().host, 'ovinci.bravuni.dev');
    expect(
      isOriaLink(Uri.parse('https://oria.bravuni.dev/oria/?invite=abc')),
      isTrue,
    );
    expect(
      isOriaLink(Uri.parse('https://ovinci.bravuni.dev/oria/?invite=abc')),
      isTrue,
    );
    expect(
      isOriaLink(Uri.parse('https://exemplo.com/oria/?invite=abc')),
      isFalse,
    );
  });
}
