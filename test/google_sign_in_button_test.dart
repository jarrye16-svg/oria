import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/widgets/google_sign_in_button.dart';

void main() {
  testWidgets('shows the Google G and calls onPressed', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: GoogleSignInButton(onPressed: () => taps++),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Continuar com o Google'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, GoogleSignInButton.logoAsset);
    await tester.tap(find.byType(GoogleSignInButton));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
