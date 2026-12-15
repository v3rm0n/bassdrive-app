import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';

/// A small, beat-driven playback cue separate from the static landscape.
class ShortwaveWordmark extends StatefulWidget {
  const ShortwaveWordmark({
    super.key,
    this.size = 26,
    required this.isPlaying,
    this.accent = AppColors.signal,
  });

  final double size;
  final bool isPlaying;

  final Color accent;

  @override
  State<ShortwaveWordmark> createState() => _ShortwaveWordmarkState();
}

class _ShortwaveWordmarkState extends State<ShortwaveWordmark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: AppMotion.beat,
  );

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sync();
  }

  @override
  void didUpdateWidget(ShortwaveWordmark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) _sync();
  }

  void _sync() {
    final shouldAnimate = widget.isPlaying && !_reduceMotion;
    if (shouldAnimate && !_beat.isAnimating) {
      _beat.repeat();
    } else if (!shouldAnimate && _beat.isAnimating) {
      _beat
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Transform(
        transform: Matrix4.skewX(-.13),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          RepaintBoundary(
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _Levels(_beat, widget.accent),
            ),
          ),
          const SizedBox(width: 6),
          Text('BASSDRIVE',
              style: AppTypography.display(
                  size: widget.size, weight: FontWeight.w900)),
        ]),
      ),
    );
  }
}

/// Scale the bars and lettering together as part of the episode artwork.
class PlayedWordmark extends StatelessWidget {
  const PlayedWordmark({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.fill,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.skewX(-.14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(
                  size: const Size(18, 20),
                  painter: _Levels(null, AppColors.signal)),
              const SizedBox(width: 3),
              Text('PLAYED',
                  textScaler: TextScaler.noScaling,
                  style: AppTypography.display(
                      size: 21, weight: FontWeight.w900, letterSpacing: .25)),
            ]),
          ),
        ),
      );
}

class _Levels extends CustomPainter {
  _Levels(this.beat, this.color) : super(repaint: beat);
  final Animation<double>? beat;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final phase = beat?.value;
    for (var i = 0; i < 5; i++) {
      final rest = 1 - (i - 2).abs() * .32;
      final level = phase == null
          ? rest
          : rest * (.84 + .16 * math.cos(phase * math.pi * 2 + i));
      canvas.drawRect(
          Rect.fromCenter(
            center: Offset((i + .5) * size.width / 5, size.height / 2),
            width: size.width * .135,
            height: size.height * level,
          ),
          paint);
    }
  }

  @override
  bool shouldRepaint(_Levels old) => old.color != color || old.beat != beat;
}
