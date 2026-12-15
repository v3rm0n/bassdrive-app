import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';
import 'show_art.dart';

part 'episode_landscapes.dart';

class HorizonPainter extends CustomPainter {
  const HorizonPainter(this.art, this.thumbnail, this.topInset);

  final ShowArt art;
  final bool thumbnail;
  final double topInset;

  @override
  void paint(Canvas canvas, Size size) {
    final height = size.height - topInset;
    if (size.isEmpty || height <= 0) return;
    final bounds = Offset.zero & size;
    final p = art.palette;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, topInset + height * .78),
            [p.near, p.far, p.sky, p.horizon],
            const [0, .33, .66, 1],
          ));

    // The terrain fills the available width. Keep celestial bodies circular
    // and below the safe area, including in the wide desktop player.
    canvas.save();
    canvas.clipRect(bounds);
    canvas.translate(0, topInset);
    // The original scenes stretch the landscape and correct the sun. The
    // newer ones extend the sides of a fixed-height scene on wide screens.
    final width = art.scene.isOriginal ? 1000.0 : 1000 * size.width / height;
    canvas.scale(size.width / width, height / 1000);
    if (art.seed.isOdd) {
      canvas.translate(width, 0);
      canvas.scale(-1, 1);
    }
    // Scene coordinates start below the notch. The sky extends above that
    // origin so the status bar doesn't cut off the stars or aurora.
    final scene = _Scene(canvas, art, thumbnail,
        art.scene.isOriginal ? height / size.width : 1, width,
        skyTop: -1000 * topInset / height);
    switch (art.scene) {
      case Horizon.city:
        scene.city();
      case Horizon.aurora:
        scene.aurora();
      case Horizon.coast:
        scene.coast();
      case Horizon.dunes:
        scene.dunes();
      case Horizon.orbit:
        scene.orbit();
      case Horizon.canyon:
        scene.canyon();
      case Horizon.relayRidge:
        scene.relayRidge();
      case Horizon.iceFloe:
        scene.iceFloe();
      case Horizon.nightDrive:
        scene.nightDrive();
      case Horizon.moonfall:
        scene.moonfall();
      case Horizon.crossing:
        scene.crossing();
      case Horizon.eclipse:
        scene.eclipse();
      case Horizon.updraft:
        scene.updraft();
      case Horizon.deepCurrent:
        scene.deepCurrent();
    }
    canvas.restore();

    if (!thumbnail) {
      final shade = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [
          Color(0xbb151413),
          Colors.transparent,
          Colors.transparent,
          AppColors.background
        ],
        stops: [
          0,
          (topInset + height * .38) / size.height,
          (topInset + height * .68) / size.height,
          1
        ],
      );
      canvas.drawRect(bounds, Paint()..shader = shade.createShader(bounds));
    }
  }

  @override
  bool shouldRepaint(HorizonPainter old) =>
      old.art.seed != art.seed ||
      old.art.scene != art.scene ||
      old.art.palette != art.palette ||
      old.thumbnail != thumbnail ||
      old.topInset != topInset;
}

class _Scene {
  _Scene(this.canvas, ShowArt art, this.small, this.aspect, this.width,
      {required this.skyTop})
      : p = art.palette,
        random = Random(art.seed);

  final Canvas canvas;
  final SunsetPalette p;
  final Random random;
  final bool small;
  final double aspect;
  final double width;
  final double skyTop;
  final _paint = Paint();

  double between(double a, double b) => a + random.nextDouble() * (b - a);

  Paint fill(Color color) => _paint
    ..style = PaintingStyle.fill
    ..shader = null
    ..color = color;

  Paint gradient(double top, double bottom, List<Color> colors) =>
      fill(Colors.white)
        ..shader = ui.Gradient.linear(Offset(0, top), Offset(0, bottom), colors,
            List.generate(colors.length, (i) => i / (colors.length - 1)));

  Paint stroke(Color color, double width) => fill(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;

  void rect(double x, double y, double w, double h, Color color) =>
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), fill(color));

  void sun(double x, double y, double radius, {bool stripes = true}) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(aspect, 1);
    canvas.drawCircle(
        Offset.zero,
        radius * 1.65,
        fill(Colors.white)
          ..shader = ui.Gradient.radial(Offset.zero, radius * 1.65,
              [p.glow.withAlpha(165), p.glow.withAlpha(0)]));
    canvas.drawCircle(
        Offset.zero,
        radius,
        gradient(-radius, radius,
            stripes ? [p.sun, p.glow, p.horizon] : [p.sun, p.glow]));
    if (stripes) {
      final count = small ? 5 : 12;
      for (var i = 0; i < count; i++) {
        final t = i / count;
        final half = radius * sqrt(1 - t * t);
        rect(-half, radius * t, half * 2, radius * (.1 + t) * .85 / count,
            p.far.withAlpha(135));
      }
    }
    canvas.restore();
  }

  void stars() {
    if (small) return;
    for (var i = 0; i < 115; i++) {
      final x = between(0, width), y = between(skyTop, 480);
      final r = between(.6, 2.4);
      canvas.drawCircle(Offset(x, y), r, fill(p.sun.withAlpha(180)));
      if (i % 18 == 0) {
        rect(x - 1, y - 7, 2, 14, p.sun);
        rect(x - 6, y - 1, 12, 2, p.sun);
      }
    }
  }

  void birds(double x, double y) {
    if (small) return;
    for (var i = 0; i < 22; i++) {
      rect(between(0, 1000), between(272, 477), between(44, 196), between(1, 4),
          p.sun.withAlpha(70));
    }
    for (var i = 0; i < 6; i++) {
      final u = x + between(0, 180), v = y + between(0, 75), r = between(8, 19);
      canvas.drawPath(
          Path()
            ..moveTo(u - r, v - r * .3)
            ..quadraticBezierTo(u - r * .2, v - r * .3, u, v + r * .2)
            ..quadraticBezierTo(u + r * .2, v - r * .5, u + r, v - r * .55),
          stroke(p.near, 3));
    }
  }

  // Sample the silhouette once and reuse it for both the fill and rim.
  Path curve(double Function(double) y, {double rough = 0}) {
    final path = Path();
    final count = small ? 64 : 260;
    var noise = 0.0;
    for (var i = 0; i <= count; i++) {
      final x = i * width / count;
      if (rough > 0) noise = noise * .91 + between(-rough, rough);
      final v = y(x) + noise;
      if (i == 0) {
        path.moveTo(x, v);
      } else {
        path.lineTo(x, v);
      }
    }
    return path;
  }

  void ridge(double Function(double) y, Color color,
      {double rough = 4, Color? rim}) {
    final edge = curve(y, rough: rough);
    if (rim != null) canvas.drawPath(edge, stroke(rim, small ? 12 : 5));
    canvas.drawPath(
        edge
          ..lineTo(width, 1000)
          ..lineTo(0, 1000)
          ..close(),
        fill(color));
  }

  void water(double y, double x, double spread) {
    canvas.drawRect(Rect.fromLTRB(0, y, width, 1000),
        gradient(y, 950, [p.sky, p.mid, p.ink]));
    if (!small) {
      for (var i = 0; i < 220; i++) {
        rect(
            between(0, width),
            between(y, 960),
            between(10, 110),
            between(1, 4),
            i.isEven ? p.ink.withAlpha(50) : p.glow.withAlpha(45));
      }
    }
    final count = small ? 16 : 87;
    for (var i = 0; i < count; i++) {
      final t = i / count;
      final w = spread * between(.2, 1.2) * (1 - .65 * t);
      rect(x + between(-.5, .5) * spread - w / 2, y + t * 296, w,
          small ? 10 : between(2, 7), p.sun.withAlpha((190 * (1 - t)).round()));
    }
  }

  void city() {
    final x = between(325, 433);
    sun(x, 448, 254);
    birds(80, 210);
    ridge((u) => 540 + 48 * sin(.009 * u), p.far);
    for (var layer = 0; layer < 3; layer++) {
      final color = [p.mid, p.near, p.ink][layer];
      for (var u = 0.0; u < 1000;) {
        final w = between(18, 44) + layer * 4;
        final y = between(450, 562) + layer * 29 - 22 * cos(u * .009);
        canvas.drawPath(
            Path()
              ..moveTo(u, 650)
              ..lineTo(u, y)
              ..lineTo(u + w * .5, y - w * .5)
              ..lineTo(u + w, y)
              ..lineTo(u + w, 650)
              ..close(),
            fill(color));
        if (!small) {
          for (var v = y + 10; v < 618; v += 18) {
            if (random.nextBool()) rect(u + w * .5, v, 4, 6, p.glow);
          }
        }
        u += w - 1;
      }
    }
    void spire(double u, double y, double w) {
      rect(u - w / 2, y, w, 635 - y, p.ink);
      canvas.drawPath(
          Path()
            ..moveTo(u - w * .56, y + 1)
            ..lineTo(u - w * .38, y - w * .8)
            ..lineTo(u - w * .25, y - w * .52)
            ..lineTo(u, y - w * 2.15)
            ..lineTo(u + w * .25, y - w * .52)
            ..lineTo(u + w * .38, y - w * .8)
            ..lineTo(u + w * .56, y + 1)
            ..close(),
          fill(p.ink));
      for (final d in [-.24, 0, .24]) {
        rect(u + w * d - 2.5, y + 32, 5, 21, p.horizon);
      }
    }

    spire(165, 475, 43);
    spire(700, 411, 73);
    spire(792, 388, 73);
    water(636, x, 186);
    rect(0, 608, 1000, 19, p.ink);
    for (var a = -145.0; a < 1000; a += 210) {
      canvas.drawPath(
          Path()
            ..moveTo(a, 696)
            ..lineTo(a, 614)
            ..lineTo(a + 211, 614)
            ..lineTo(a + 211, 696)
            ..lineTo(a + 193, 696)
            ..cubicTo(a + 185, 609, a + 25, 609, a + 17, 696)
            ..close(),
          fill(p.ink));
      rect(a - 3, 576, 6, 36, p.ink);
      canvas.drawCircle(Offset(a, 575), 5, fill(p.glow));
      if (!small) {
        for (var i = 0; i < 12; i++) {
          rect(
              a - between(8, 23), between(696, 755), between(18, 49), 3, p.ink);
        }
      }
    }
    ridge((u) => 885 - 140 * pow((u - 415) / 615, 2) + 18 * sin(u * .019),
        p.near);
    ridge((u) => 943.0 - 125 * pow((u - 565) / 620, 2), p.ink);
  }

  void aurora() {
    final x = between(600, 749);
    stars();
    // Fade each ribbon along its own contour. Stacking faint rectangular
    // gradients left a horizontal band where their transparency changed.
    for (var j = 0; j < 3; j++) {
      final light = j == 2 ? p.glow : p.sky;
      final vertices = <Offset>[];
      final colors = <Color>[];
      final steps = small ? 64 : 260;
      for (var i = 0; i <= steps; i++) {
        final u = i * 1000 / steps;
        final base = 310 +
            j * 59 +
            91 * sin(.005 * u + j * .5) +
            62 * cos(.0072 * u + 1.6) +
            u * .056;
        final length = 190 + 88 * cos(u * .023) + 52 * sin(u * .057);
        vertices.add(Offset(u, base - length));
        vertices.add(Offset(u, base));
        colors.add(light.withAlpha(0));
        colors.add(light.withAlpha(114));
      }
      final ribbon =
          ui.Vertices(ui.VertexMode.triangleStrip, vertices, colors: colors);
      canvas.drawVertices(ribbon, BlendMode.modulate, fill(Colors.white));
      ribbon.dispose();
    }
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(x, 318), width: 190 * aspect, height: 190),
        fill(p.sun));
    ridge((u) => 496 + 76 * cos(u * .007 + 1) - 37 * sin(.018 * u).abs(), p.far,
        rough: 7);
    ridge((u) => 520 + 88 * sin(u * .005 - 1.8) + 26 * cos(.014 * u), p.mid);
    ridge(
        (u) => 603 - 100 * (u - 600).abs() / 550 + 25 * sin(.012 * u), p.near);
    water(609, x, 85);
    void bank(double end, double y, double height, Color color) {
      final direction = end < 500 ? -1 : 1;
      final edge = direction < 0 ? 0.0 : 1000.0;
      final shore = Path()
        ..moveTo(end, y)
        ..lineTo(edge, y - (edge - end).abs() * .26)
        ..lineTo(edge, y + (edge - end).abs() * .3)
        ..close();
      canvas.drawPath(shore, fill(color));
      final trees = Path();
      for (var d = 0.0; d < (edge - end).abs(); d += between(9, 21)) {
        final u = end + d * direction, v = y - d * .26 + 5;
        final h = height * (.13 + d / 385) * between(.4, 1.1);
        final tiers = small ? 2 : 6;
        for (var i = 0; i < tiers; i++) {
          final t = (i + 1) / tiers;
          final base = v - h * (1 - t) * .77;
          final w = h * (.035 + .105 * t);
          trees
            ..moveTo(u - w, base)
            ..lineTo(u, base - h * (.23 + .77 / tiers))
            ..lineTo(u + w, base)
            ..close();
        }
      }
      canvas.drawPath(trees, fill(color));
    }

    bank(468, 696, 100, p.near);
    bank(648, 769, 185, p.near);
    bank(340, 847, 475, p.ink);
    bank(755, 920, 565, p.ink);
  }

  void coast() {
    final x = between(610, 720);
    sun(x, 465, 170);
    birds(280, 285);
    ridge((u) => 558 + sin(u * .008) * 15, p.far);
    water(565, x, 162);
    outcrop(315, 600, 108, 124, p.mid, p.far);
    outcrop(92, 646, 217, 292, p.near, p.mid);
    outcrop(823, 635, 123, 128, p.mid, p.far);
    for (var j = 0; j < 6; j++) {
      final y = 678.0 + 52 * j;
      double wave(double u) =>
          y +
          (19 + j * 6) * sin(.006 * u + j * 2) +
          11 * sin(.015 * u + j) +
          .08 * (j.isOdd ? 1 : -1) * (u - 500);
      final edge = curve(wave, rough: 2);
      canvas.drawPath(edge, stroke(p.sun, small ? 11 : 5));
      canvas.drawPath(
          edge
            ..lineTo(1000, 1000)
            ..lineTo(0, 1000)
            ..close(),
          gradient(y - 34, y + 70, [p.sky, p.mid, p.near]));
      if (!small) {
        for (var i = 1; i < 6; i++) {
          canvas.drawPath(
              curve((u) => wave(u) + i * 5 * (1.8 + sin(u * .008 + j))),
              stroke(p.glow.withAlpha(110), 1.8));
        }
      }
    }
  }

  void dunes() {
    final x = between(338, 470);
    sun(x, 475, 325);
    birds(580, 301);
    final shadows = [p.sky, p.far, p.mid, p.mid, p.near, p.near, p.ink];
    for (var j = 0; j < 7; j++) {
      final y = 510.0 + j * 63, a = sin(j * 3.1 + 1.3);
      double dune(double u) =>
          y + 71 * sin(.005 * u + 1.95 * j) + a * 47 * sin(.008 * u + j * .9);
      final shade = shadows[j];
      final edge = curve(dune);
      canvas.drawPath(edge, stroke(p.glow.withAlpha(170), 4));
      final colors =
          j.isOdd ? [shade, p.horizon, shade] : [p.horizon, shade, shade];
      canvas.drawPath(
          edge
            ..lineTo(1000, 1000)
            ..lineTo(0, 1000)
            ..close(),
          fill(Colors.white)
            ..shader = ui.Gradient.linear(Offset(180, y - 46),
                Offset(915, y + 100), colors, const [0, .5, 1]));
      if (!small) {
        for (var n = 1; n < 9; n++) {
          canvas.drawPath(
              curve((u) => dune(u) + n * 7 * (1.05 + cos(.006 * u + j))),
              stroke(p.glow.withAlpha(75), 1.6));
        }
      }
    }
  }

  void orbit() {
    final x = between(475, 595);
    stars();
    canvas.save();
    canvas.translate(x, 410);
    canvas.scale(aspect, 1);
    canvas.rotate(-.37);
    void rings(double start) {
      final count = small ? 5 : 25;
      for (var i = 0; i < count; i++) {
        final t = i / count;
        final ring = Rect.fromCenter(
            center: Offset.zero, width: 680 + 340 * t, height: 108 + 64 * t);
        canvas.drawArc(
            ring,
            start,
            pi,
            false,
            stroke(p.sun.withAlpha(t > .4 && t < .78 ? 195 : 110),
                small ? 25 : 5));
      }
    }

    rings(pi);
    canvas.drawCircle(Offset.zero, 213,
        gradient(-210, 190, [p.sun, p.horizon, p.far, p.mid]));
    rings(0);
    canvas.restore();
    canvas.drawOval(
        Rect.fromCenter(
            center: const Offset(185, 268), width: 52 * aspect, height: 52),
        gradient(242, 294, [p.sun, p.sky]));
    final colors = [p.far, p.mid, p.near, p.near, p.ink];
    for (var i = 0; i < 5; i++) {
      final base = 625.0 + 77 * i;
      double mountain(double u) =>
          base +
          78 * sin(u * .006 + i * 2.3) -
          145 * ((u - 510) / 620).abs() -
          60 * cos(u * .016 + 2 * i).abs();
      ridge(mountain, colors[i], rough: 8, rim: p.horizon);
      if (!small) {
        for (var j = 1; j < 8; j++) {
          canvas.drawPath(curve((u) => mountain(u + j * 5) + j * 9),
              stroke(p.horizon.withAlpha(75), 1.6));
        }
      }
    }
  }

  // A sea stack or mesa, lit on the face toward the middle of the scene.
  void outcrop(
      double x, double y, double w, double h, Color shadow, Color light) {
    canvas.save();
    canvas.translate(x < 500 ? x : x + w, y);
    canvas.scale(x < 500 ? w : -w, h);
    canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(.16, -.3)
          ..lineTo(.26, -.86)
          ..lineTo(.32, -.89)
          ..lineTo(.35, -.99)
          ..lineTo(.69, -1)
          ..lineTo(.73, -.81)
          ..lineTo(.77, -.79)
          ..lineTo(.81, -.41)
          ..lineTo(.94, -.17)
          ..lineTo(1, 0)
          ..close(),
        fill(shadow));
    canvas.drawPath(
        Path()
          ..moveTo(.69, -1)
          ..lineTo(.77, -.79)
          ..lineTo(.81, -.41)
          ..lineTo(.94, -.17)
          ..lineTo(.65, -.26)
          ..close(),
        fill(light));
    if (!small) {
      for (var i = 0; i < 12; i++) {
        rect(between(.36, .65), -.84, between(.003, .012), between(.18, .62),
            light.withAlpha(96));
      }
    }
    canvas.restore();
  }

  void canyon() {
    final x = between(425, 510);
    sun(x, 425, 131, stripes: false);
    ridge((u) => 584 + 17 * cos(u * .019), p.sky);
    outcrop(530, 625, 181, 212, p.far, p.sky);
    outcrop(110, 660, 264, 285, p.mid, p.sky);
    outcrop(624, 667, 310, 365, p.mid, p.far);
    canvas.drawRect(const Rect.fromLTRB(0, 623, 1000, 1000),
        gradient(623, 989, [p.sky, p.far, p.near]));
    if (!small) {
      for (var i = 0; i < 93; i++) {
        rect(between(0, 1000), between(625, 915), between(70, 270),
            between(2, 8), p.mid.withAlpha(60));
      }
    }
    final river = Path()..moveTo(480 + sin(-.25) * 34, 623);
    for (var i = 0; i <= 200; i++) {
      final t = 1 - (1 - i / 100).abs();
      final u = 480 + sin(t * 12 - .25) * (34 + 220 * t);
      final w = 6 + t * t * 169;
      river.lineTo(u + (i < 100 ? -w : w), 623 + t * 310);
    }
    canvas.drawPath(river..close(), gradient(623, 930, [p.sun, p.glow]));
    outcrop(-305, 795, 561, 574, p.near, p.far);
    outcrop(724, 797, 471, 416, p.near, p.far);
    ridge(
        (u) => 878 - 205 * (u - 520).abs() / 580 + 21 * sin(.016 * u), p.near);
    ridge((u) => 943 - 253 * (u - 420).abs() / 710 + 31 * sin(.011 * u), p.ink,
        rough: 7);
  }
}
