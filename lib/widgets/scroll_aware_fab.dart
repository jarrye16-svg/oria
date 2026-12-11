import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Esconde o botão flutuante enquanto a pessoa rola a lista para baixo e o
/// mostra de novo ao rolar para cima ou ao chegar ao fim.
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
    if (metrics.pixels >= metrics.maxScrollExtent - 24 ||
        metrics.pixels <= metrics.minScrollExtent) {
      _set(true);
    } else if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse) _set(false);
      if (notification.direction == ScrollDirection.forward) _set(true);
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
        return IgnorePointer(
          ignoring: !visible,
          child: ExcludeSemantics(
            excluding: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, 2),
              duration: const Duration(milliseconds: 180),
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: child,
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }
}
