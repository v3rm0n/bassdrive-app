import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';

/// The feed has no cover images. Use the same landscape on every device,
/// including offline, even if a recording includes the host in its title.
class PlayerHeroCover extends StatelessWidget {
  const PlayerHeroCover(
      {super.key, required this.name, this.size, this.topInset = 0});

  final String name;
  final double? size;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final key =
        name.toLowerCase().split(RegExp(r'\s+(?:-|with)\s+')).first.trim();
    final seed =
        key.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    final thumbnail = size != null;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(thumbnail ? AppRadii.sm : 0),
        child: CustomPaint(
          size: thumbnail ? Size.square(size!) : Size.infinite,
          isComplex: true,
          painter: _Landscape(seed, thumbnail, topInset),
        ),
      ),
    );
  }
}

class _Landscape extends CustomPainter {
  const _Landscape(this.seed, this.thumbnail, this.topInset);
  final double topInset;
  final int seed;
  final bool thumbnail;

  static const _skies = [
    [
      Color(0xff912617),
      Color(0xffff6226),
      Color(0xffffb54c),
      Color(0xffffea96)
    ],
    [
      Color(0xff19274d),
      Color(0xff6475d7),
      Color(0xffed9392),
      Color(0xffffe7ba)
    ],
    [
      Color(0xff033343),
      Color(0xff1a8983),
      Color(0xff86dba9),
      Color(0xffffffbd)
    ],
    [
      Color(0xff532052),
      Color(0xffbe4677),
      Color(0xffffa587),
      Color(0xffffe7b0)
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height - topInset;
    final bounds = Offset.zero & size;
    final sky = _skies[(seed + 1) % _skies.length];
    final random = math.Random(seed);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [sky[0], sky[1], sky[2], sky[1]],
      ).createShader(bounds);
    canvas.drawRect(bounds, paint);
    canvas.translate(0, topInset);
    final radius = math.min(w * .225, h * (thumbnail ? .31 : .245));
    final sun = Offset(w * (.38 + random.nextDouble() * .24), h * .47);
    final disc = Rect.fromCircle(center: sun, radius: radius);
    paint.shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [sky[3], sky[2]],
    ).createShader(disc);
    canvas.drawCircle(sun, radius, paint);
    paint
      ..shader = null
      ..color = sky[1].withValues(alpha: .55);
    for (var i = 0; i < 14; i++) {
      canvas.drawRect(
          Rect.fromLTWH(disc.left, sun.dy + radius * i / 14, disc.width,
              radius * (i + 1) / 420),
          paint);
    }

    final points = thumbnail ? 78 : 420;
    final phase = random.nextDouble() * math.pi;
    for (var layer = 0; layer < 7; layer++) {
      var noise = 0.0;
      final ridge = <Offset>[];
      for (var i = 0; i <= points; i++) {
        final x = i / points;
        noise = noise * .93 + (random.nextDouble() - .5) * .013;
        final y = .505 +
            layer * .058 +
            .068 * math.sin(x * 6 + layer * 2 + phase) +
            .032 * math.cos(x * 14 + layer) +
            noise;
        ridge.add(Offset(x * w, y * h));
      }
      paint.color = layer < 3
          ? sky[0].withValues(alpha: .38 + .25 * layer)
          : AppColors.background;
      canvas.drawPath(
          Path()
            ..addPolygon(ridge, false)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          paint);
      if (layer >= 4) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = thumbnail ? .45 : .65;
        for (var n = 0; n < (thumbnail ? 3 : 13); n++) {
          paint.color = sky[1].withValues(alpha: .62 - n * .043);
          final line = Path();
          for (final (i, p) in ridge.indexed) {
            final y =
                p.dy + n * h * .007 * (1.6 + math.sin(7 * i / points + layer));
            if (i == 0) {
              line.moveTo(0, y);
            } else {
              line.lineTo(p.dx, y);
            }
          }
          canvas.drawPath(line, paint);
        }
        paint.style = PaintingStyle.fill;
      }
    }
    if (!thumbnail) {
      canvas.translate(0, -topInset);
      paint.shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xbb151413),
          Colors.transparent,
          Colors.transparent,
          AppColors.background
        ],
        stops: [0, .38, .66, 1],
      ).createShader(bounds);
      canvas.drawRect(bounds, paint);
    }
  }

  @override
  bool shouldRepaint(_Landscape old) =>
      old.seed != seed ||
      old.topInset != topInset ||
      old.thumbnail != thumbnail;
}
