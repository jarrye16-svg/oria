import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

enum VinciMood {
  idle('Vinci'),
  reading('Lendo a mensagem'),
  thinking('Conferindo'),
  replied('Respondeu'),
  celebrating('Registrado'),
  alert('Há itens para revisar'),
  unsure('Precisa de mais detalhes');

  const VinciMood(this.label);
  final String label;
}

class VinciMascot extends StatefulWidget {
  const VinciMascot(
      {super.key,
      required this.mood,
      required this.placeholder,
      this.deferLoad = false,
      this.size = 112});
  final double size;
  final VinciMood mood;
  final Widget placeholder;
  final bool deferLoad;

  @override
  State<VinciMascot> createState() => _VinciMascotState();
}

class _VinciMascotState extends State<VinciMascot>
    with SingleTickerProviderStateMixin {
  static const _asset = AssetImage('assets/images/vinci_aprovado.webp');
  late final _motion = AnimationController(vsync: this);
  ImageStream? _stream;
  ImageInfo? _image;
  Timer? _idleTimer;
  bool _canAnimate = false;
  bool _failed = false;
  Timer? _assetTimer;
  late final _imageListener = ImageStreamListener((info, _) {
    if (!mounted) {
      info.dispose();
      return;
    }
    final old = _image;
    setState(() => _image = info);
    old?.dispose();
    _play();
  }, onError: (_, __) {
    if (mounted) setState(() => _failed = true);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allowed = TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    if (_canAnimate != allowed) {
      _canAnimate = allowed;
      _play();
    }
    if (_stream == null && !_failed && _assetTimer == null) {
      if (widget.deferLoad) {
        _assetTimer = Timer(const Duration(milliseconds: 350), _loadAsset);
      } else {
        _loadAsset();
      }
    }
  }

  void _loadAsset() {
    if (!mounted) return;
    _stream = _asset.resolve(createLocalImageConfiguration(context));
    _stream!.addListener(_imageListener);
  }

  @override
  void didUpdateWidget(VinciMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) _play();
  }

  void _play() {
    _idleTimer?.cancel();
    _motion.stop();
    if (!_canAnimate || _image == null) return;
    _motion.duration = switch (widget.mood) {
      VinciMood.idle => const Duration(milliseconds: 2200),
      VinciMood.reading ||
      VinciMood.unsure =>
        const Duration(milliseconds: 850),
      VinciMood.thinking => const Duration(milliseconds: 1400),
      _ => const Duration(milliseconds: 1700),
    };
    _motion.forward(from: 0);
    if (widget.mood == VinciMood.idle) {
      _idleTimer = Timer(const Duration(seconds: 8), _play);
    }
  }

  @override
  void dispose() {
    _assetTimer?.cancel();
    _idleTimer?.cancel();
    _stream?.removeListener(_imageListener);
    _image?.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image?.image;
    return RepaintBoundary(
      child: Semantics(
        image: true,
        label: 'Vinci. ${widget.mood.label}',
        child: SizedBox.square(
          dimension: widget.size,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: image == null
                ? Center(child: widget.placeholder)
                : CustomPaint(
                    painter:
                        _VinciFrames(image, widget.mood, _motion, _canAnimate),
                  ),
          ),
        ),
      ),
    );
  }
}

class _VinciFrames extends CustomPainter {
  final ui.Image atlas;
  final VinciMood mood;
  final Animation<double> progress;
  final bool animated;

  _VinciFrames(this.atlas, this.mood, this.progress, this.animated)
      : super(repaint: animated ? progress : null);

  @override
  void paint(Canvas canvas, Size size) {
    final portrait = size.width <= 56;
    final pose = switch (mood) {
      VinciMood.idle => portrait ? 0 : 1,
      VinciMood.reading => 2,
      VinciMood.thinking => 3,
      VinciMood.replied => 4,
      VinciMood.celebrating => 5,
      VinciMood.alert || VinciMood.unsure => 6,
    };
    final t = progress.value;
    final wave = animated ? math.sin(math.pi * t) : 0.0;
    final angle = switch (mood) {
      VinciMood.idle => .024,
      VinciMood.reading => .018,
      VinciMood.thinking => -.025,
      VinciMood.replied => .036,
      VinciMood.celebrating => .02,
      VinciMood.alert => -.014,
      VinciMood.unsure => -.04,
    };
    // Keep a one-pixel inset so bilinear filtering cannot sample adjacent cells.
    final source = Rect.fromLTWH(
        (pose % 4) * 224.0 + 1, (pose ~/ 4) * 224.0 + 1, 222, 222);
    final bounds = Offset.zero & size;
    final center = bounds.center;
    final scale = 1 + wave * (mood == VinciMood.celebrating ? .075 : .046);
    canvas.clipRect(bounds);
    canvas.drawColor(const Color(0xffb6d5e8), BlendMode.srcOver);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(wave * angle);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawImageRect(
        atlas, source, bounds, Paint()..filterQuality = FilterQuality.low);
    if (animated && mood == VinciMood.idle && (t - .58).abs() < .049) {
      final eyelid = Paint()..color = const Color(0xffcdbfa9);
      final lash = Paint()
        ..color = const Color(0xff4b3d31)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * .012;
      for (final x in portrait ? [.383, .624] : [.39, .622]) {
        final eye = Rect.fromCenter(
          center: Offset(size.width * x, size.height * .421),
          width: size.width * .117,
          height: size.height * .106,
        );
        canvas.drawOval(eye, eyelid);
        canvas.drawArc(eye.deflate(size.width * .015), .30, 2.55, false, lash);
      }
    }
    canvas.restore();
    if (animated && mood == VinciMood.celebrating && wave > 0) {
      final light = Paint()
        ..color = const Color(0xfff6d67e).withValues(alpha: wave);
      canvas.drawCircle(
          Offset(size.width * .18, size.height * (.3 - .1 * wave)), 2.5, light);
      canvas.drawCircle(
          Offset(size.width * .85, size.height * (.26 - .12 * wave)), 3, light);
    }
  }

  @override
  bool shouldRepaint(_VinciFrames old) =>
      old.atlas != atlas || old.mood != mood || old.animated != animated;
}
