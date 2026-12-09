import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/widgets/parlavinci_signature.dart';

void main() {
  testWidgets('shows the "by Parlavinci" signature with the logo',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: ParlavinciSignature())),
      ),
    );
    expect(find.text('by'), findsOneWidget);
    expect(find.byType(ParlavinciLogo), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the Parlavinci brand card', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: ParlavinciBrandCard())),
      ),
    );
    expect(find.text('Um produto Parlavinci'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      ParlavinciLogo.lightInk,
    );
    expect(tester.takeException(), isNull);
  });
}
