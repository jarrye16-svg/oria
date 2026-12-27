import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/widgets/scroll_aware_fab.dart';

void main() {
  testWidgets('Novo volta em uma parada no meio da lista', (tester) async {
    final controller = FabScrollController();
    addTearDown(controller.dispose);
    late BuildContext inner;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      inner = context;
      return const SizedBox();
    })));
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 1200,
      pixels: 400,
      viewportDimension: 500,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 1,
    );
    controller.handle(UserScrollNotification(
        metrics: metrics, context: inner, direction: ScrollDirection.reverse));
    expect(controller.visible, isFalse);
    controller.handle(ScrollEndNotification(metrics: metrics, context: inner));
    expect(controller.visible, isTrue);
  });
}
