import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Esconde o botão flutuante durante a rolagem para baixo e o mostra ao parar.
///
/// No iPhone, o "+ Novo" ficava sobre o menu (⋮) e o valor dos itens,
/// obrigando a rolar para conseguir tocar neles.
class FabScrollController extends ChangeNotifier {
  bool _visible = true;
  bool get visible => _visible;

  void show() => _set(true);

  void _set(bool value) {
    if (_visible == value) return;
    _visible = value;
    notifyListeners();
  }

  /// Use em um NotificationListener<ScrollNotification> em volta da lista.
  bool handle(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    if (notification is ScrollEndNotification) {
      _set(true);
    } else if (notification is UserScrollNotification) {
      _set(notification.direction != ScrollDirection.reverse);
    } else if (notification is ScrollUpdateNotification) {
      final change = notification.scrollDelta ?? 0;
      if (change != 0) _set(change < 0);
    }
    return false;
  }
}

class ScrollAwareFab extends StatelessWidget {
  final FabScrollController controller;
  final Widget child;

  const ScrollAwareFab({
    super.key,
    required this.controller,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final visible = controller.visible;
        final duration = MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180);
        return IgnorePointer(
          ignoring: !visible,
          child: ExcludeSemantics(
            excluding: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, 2),
              duration: duration,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: duration,
                child: TickerMode(enabled: visible, child: child!),
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }
}
