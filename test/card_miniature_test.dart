import 'package:flutter_test/flutter_test.dart';
import 'package:oria/widgets/card_miniature.dart';

void main() {
  test('identifica emissores já cadastrados e respeita o emissor explícito',
      () {
    expect(CardArtwork.resolve('', 'Nubank da casa'), CardArtwork.plum);
    expect(CardArtwork.resolve('  NEON ', 'Viagens'), CardArtwork.tide);
    expect(CardArtwork.resolve('', 'Mercado Pago'), CardArtwork.mosaic);
    expect(CardArtwork.resolve('', 'Banco Inter'), CardArtwork.sunset);
    expect(CardArtwork.resolve('', 'Internacional'), CardArtwork.slate);
    expect(CardArtwork.resolve('Outro banco', 'Inter'), CardArtwork.slate);
  });
}
