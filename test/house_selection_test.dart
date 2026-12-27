import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/models/house.dart';
import 'package:oria/screens/house_selection_screen.dart';

void main() {
  const houses = [
    House(id: 'a', name: 'Casa A', role: 'admin'),
    House(id: 'b', name: 'Casa B', role: 'member'),
  ];

  Widget screen({VoidCallback? onBack}) => MaterialApp(
        home: HouseSelectionScreen(
          houses: houses,
          selectedHouseId: 'a',
          onSelected: (_) {},
          onAddHouse: () {},
          onBack: onBack,
        ),
      );

  testWidgets('com casa atual, Voltar retorna sem trocar de casa', (t) async {
    var backs = 0;
    await t.pumpWidget(screen(onBack: () => backs++));
    await t.tap(find.byTooltip('Voltar'));
    expect(backs, 1);
  });

  testWidgets('sem casa escolhida, não mostra Voltar', (t) async {
    await t.pumpWidget(screen());
    expect(find.byTooltip('Voltar'), findsNothing);
  });
}
