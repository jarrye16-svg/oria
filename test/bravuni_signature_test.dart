import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/widgets/bravuni_signature.dart';

void main() {
  testWidgets('shows the Bravuni mark and the "by Bravuni" signature',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Center(child: BravuniSignature()))),
    );
    expect(find.text('by'), findsOneWidget);
    expect(find.text('Bravuni'), findsOneWidget);
    expect(find.byType(BravuniMark), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
