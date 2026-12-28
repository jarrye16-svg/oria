import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/legal.dart';
import 'package:oria/screens/login_screen.dart';
import 'package:oria/widgets/legal_links.dart';

void main() {
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLoggedIn: () async {})),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('login mostra o rodapé legal e não pede aceite', (tester) async {
    await open(tester);
    expect(find.byType(LegalFooter), findsOneWidget);
    expect(find.textContaining(legalContactEmail), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cadastro exige aceite que começa desmarcado', (tester) async {
    await open(tester);
    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();
    CheckboxListTile box() => tester.widget(find.byType(CheckboxListTile));
    expect(box().value, isFalse);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Criar acesso'));
    await tester.pumpAndSettle();
    expect(find.text(LegalConsentField.requiredMessage), findsOneWidget);

    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(box().value, isTrue);
    expect(find.text(LegalConsentField.requiredMessage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cadastro com Google também exige o aceite', (tester) async {
    await open(tester);
    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar com o Google'));
    await tester.pumpAndSettle();
    expect(find.text(LegalConsentField.requiredMessage), findsOneWidget);
  });

  test('páginas legais ficam dentro do app', () {
    expect(termsUri.path, '/oria/termos.html');
    expect(privacyPolicyUri.path, '/oria/privacidade.html');
  });
}
