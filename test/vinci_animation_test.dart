import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oria/screens/vinci_screen.dart';
import 'package:oria/widgets/vinci_mascot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('as poses aprovadas do Vinci decodificam e cabem em 100 KiB', () async {
    final bytes = await rootBundle.load('assets/images/vinci_aprovado.webp');
    expect(bytes.lengthInBytes, lessThan(100 * 1024));
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List(
      bytes.offsetInBytes,
      bytes.lengthInBytes,
    ));
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (896, 448));
    image.dispose();
    codec.dispose();
  });

  testWidgets('estados da conversa mudam sem animação quando reduzida',
      (tester) async {
    var answer = Completer<VinciMessage>();
    final messages = <VinciMessage>[];
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: VinciScreen(
        houseName: 'Casa de teste',
        month: DateTime(2026, 12),
        conversation: messages,
        suggestions: const [],
        attention: const Text('Conta fictícia'),
        hasAttention: true,
        onAsk: (_) => answer.future,
        onReview: (_, __, ___) async => [
          (id: 'teste', updatedAt: '2026-12-13T00:00:00Z'),
        ],
        onUndo: (_) async => 1,
        onNavigate: (_, __) {},
      ),
    ));
    VinciMood mood() =>
        tester.widget<VinciMascot>(find.byType(VinciMascot)).mood;
    expect(mood(), VinciMood.alert);
    await tester.pump(const Duration(seconds: 3));
    expect(mood(), VinciMood.idle);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.enterText(find.byType(TextField), 'quanto sobra?');
    await tester.pump();
    expect(mood(), VinciMood.reading);
    await tester.tap(find.byTooltip('Enviar mensagem'));
    await tester.pump();
    expect(mood(), VinciMood.thinking);
    answer.complete(const VinciMessage('R\$ 120 de saldo previsto.'));
    await tester.pumpAndSettle();
    expect(mood(), VinciMood.replied);

    answer = Completer<VinciMessage>();
    await tester.enterText(find.byType(TextField), 'mercado');
    await tester.tap(find.byTooltip('Enviar mensagem'));
    await tester.pump();
    answer.complete(const VinciMessage('Informe o valor.', needsAmount: true));
    await tester.pumpAndSettle();
    expect(mood(), VinciMood.unsure);

    answer = Completer<VinciMessage>();
    await tester.enterText(find.byType(TextField), 'mercado 120');
    await tester.tap(find.byTooltip('Enviar mensagem'));
    await tester.pump();
    answer.complete(
        const VinciMessage('Revise a despesa.', reviewPhrase: 'mercado 120'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Revisar lançamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar lançamento'));
    await tester.pumpAndSettle();
    expect(mood(), VinciMood.celebrating);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
