part of 'horizon_painter.dart';

/// Coordinates are relative to a 1000-unit high sky. Keep the main
/// silhouette in the central square and extend the scenery to both sides.
extension _EpisodeLandscapes on _Scene {
  double get center => width / 2;

  void _line(
          double x, double y, double u, double v, Color color, double weight) =>
      canvas.drawLine(Offset(x, y), Offset(u, v), stroke(color, weight));

  void _glow(double x, double y, double r, Color color) {
    final origin = Offset(x, y);
    canvas.drawCircle(
        origin,
        r,
        fill(Colors.white)
          ..shader =
              ui.Gradient.radial(origin, r, [color, color.withAlpha(0)]));
  }

  void _forest(double Function(double) edge, Color color, double height) {
    ridge(edge, color, rough: 2);
    final trees = Path();
    for (var x = 0.0; x < width; x += small ? 20 : 10) {
      final bottom = edge(x) + 10;
      final h = height * between(.45, 1.15);
      final tiers = small ? 1 : 4;
      for (var i = 0; i < tiers; i++) {
        final t = (i + 1) / tiers;
        final base = bottom - h * (1 - t) * .79;
        final half = h * (.04 + t * .14);
        trees
          ..moveTo(x - half, base)
          ..lineTo(x, base - h * (.21 + .79 / tiers))
          ..lineTo(x + half, base)
          ..close();
      }
    }
    canvas.drawPath(trees, fill(color));
  }

  void relayRidge() {
    final x = center - between(174, 235), light = center + between(135, 180);
    stars();
    sun(light, 400, 232, stripes: false);
    for (var i = 0; i < 3; i++) {
      ridge(
          (u) =>
              510 +
              i * 78 +
              50 * sin(u * .009 + i * 2) +
              42 * cos(u * .0043 + i),
          [p.far, p.mid, p.near][i],
          rough: 6,
          rim: p.glow.withAlpha(130));
    }
    _glow(light, 570, 470, p.horizon.withAlpha(136));
    _forest((u) => 730 - 166 * exp(-pow((u - x) / 263, 2)) + 35 * sin(.007 * u),
        p.ink, 53);
    canvas.save();
    canvas.translate(x, 579);
    for (final side in [-1.0, 1.0]) {
      _line(0, -405, side * 217, 54, p.near, small ? 5 : 2);
      _line(side * 57, 50, side * 9, -367, p.ink, small ? 18 : 12);
      rect(side * 27 - 6, -357, 12, 52, p.ink);
      _line(0, -327, side * 25, -327, p.ink, 5);
    }
    final sections = small ? 5 : 10;
    for (var j = 0; j < sections; j++) {
      final y = 22 - 390 * j / sections, a = 52 - 46 * j / sections;
      _line(-a, y, a, y, p.ink, 6);
      _line(-a, y, a - 46 / sections, y - 390 / sections, p.ink, 6);
      _line(a, y, 46 / sections - a, y - 390 / sections, p.ink, 6);
    }
    _line(0, -360, 0, -482, p.ink, small ? 16 : 9);
    rect(-20, -380, 40, 17, p.ink);
    for (final y in [-482.0, -377.0, -211.0]) {
      _glow(0, y, 40, AppColors.onAir);
      canvas.drawCircle(Offset(0, y), small ? 11 : 6, fill(p.sun));
    }
    canvas.restore();
    _forest((u) => 840 + 95 * sin((u - center) * .005 + 1.5), p.near, 136);
    _forest((u) => 890 + 114 * cos((u - center) * .004), p.ink, 216);
  }

  void iceFloe() {
    stars();
    final x = center + between(174, 230);
    sun(x, 361, 148, stripes: false);
    canvas.drawCircle(
        Offset(x - 45, 319), 139, gradient(190, 500, [p.far, p.sky]));
    ridge((u) => 491 + 43 * sin(u * .007) + 30 * cos(u * .024), p.far,
        rough: 10, rim: p.glow);
    water(547, x, 201);
    void iceberg(double a, double y, double scale) {
      canvas.save();
      canvas.translate(a, y);
      canvas.scale(scale);
      canvas.drawPath(
          Path()
            ..moveTo(-296, 0)
            ..lineTo(-222, -74)
            ..lineTo(-178, -183)
            ..lineTo(-114, -195)
            ..lineTo(-43, -366)
            ..lineTo(32, -307)
            ..lineTo(103, -133)
            ..lineTo(155, -157)
            ..lineTo(259, 0)
            ..close(),
          gradient(-360, 0, [p.sun, p.sky]));
      canvas.drawPath(
          Path()
            ..moveTo(-296, 0)
            ..lineTo(-178, -183)
            ..lineTo(-152, -70)
            ..lineTo(-71, -141)
            ..lineTo(-43, -366)
            ..lineTo(32, -307)
            ..lineTo(103, -133)
            ..lineTo(154, -156)
            ..lineTo(259, 0)
            ..close(),
          gradient(-300, 10, [p.sky, p.mid]));
      canvas.drawPath(
          Path()
            ..moveTo(-43, -366)
            ..lineTo(57, -31)
            ..lineTo(32, -307)
            ..close(),
          fill(p.far));
      canvas.drawPath(
          Path()
            ..moveTo(155, -157)
            ..lineTo(259, 0)
            ..lineTo(103, 0)
            ..close(),
          fill(p.near));
      canvas.drawPath(
          Path()
            ..moveTo(-296, 4)
            ..lineTo(259, 4)
            ..lineTo(111, 128)
            ..lineTo(-26, 208)
            ..lineTo(-125, 69)
            ..close(),
          gradient(0, 220, [p.mid.withAlpha(200), p.near.withAlpha(0)]));
      rect(-305, -2, 575, 6, p.sun);
      canvas.restore();
    }

    if (width > 1750) {
      iceberg(252, 593, .7);
      iceberg(width - 289, 625, .75);
    }
    iceberg(center + 389, 594, .52);
    iceberg(center - 145, 658, 1.08);
    for (var j = 0; j < (small ? 10 : 48); j++) {
      final a = between(-100, width),
          b = between(700, 1070),
          l = between(65, 409),
          t = between(9, 43);
      canvas.drawPath(
          Path()
            ..moveTo(a, b)
            ..lineTo(a + l, b - 10)
            ..lineTo(a + l * .78, b + t + 36)
            ..lineTo(a + l * .23, b + t + 40)
            ..close(),
          fill(p.near));
      canvas.drawPath(
          Path()
            ..moveTo(a, b)
            ..lineTo(a + l, b - 10)
            ..lineTo(a + l * .8, b + t)
            ..lineTo(a + l * .23, b + t)
            ..close(),
          gradient(b, b + t, [p.glow, p.sky]));
    }
  }

  void nightDrive() {
    final x = center + between(-70, 70);
    sun(x, 397, 255);
    for (var j = 0; j < 3; j++) {
      ridge((u) => 549 + 28 * j - (u - x).abs() * .207 + 35 * sin(u * .008 + j),
          [p.far, p.mid, p.near][j],
          rim: p.glow.withAlpha(120));
    }
    rect(0, 605, width, 395, p.ink);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(x, 605);
      canvas.scale(side, 1);
      // The road markings and street lights share a vanishing point.
      for (var j = 9; j >= 0; j--) {
        final t = pow(.736, j).toDouble();
        canvas.save();
        canvas.translate(1200 * t + 40, 384 * t);
        canvas.scale(t);
        canvas.drawPath(
            Path()
              ..moveTo(0, 0)
              ..lineTo(0, -766)
              ..relativeQuadraticBezierTo(0, -64, -60, -67)
              ..relativeLineTo(-105, 0),
            stroke(p.ink, small ? 35 : 18));
        rect(-211, -831, 62, 12, p.sun);
        _glow(-174, -824, 95, p.glow);
        canvas.restore();
      }
      for (var j = 0; j < 3; j++) {
        _line(
            40, 0, 1240, 294 + j * 34, j == 0 ? p.glow : p.mid, small ? 7 : 4);
      }
      for (var j = 0; j < (small ? 9 : 18); j++) {
        final a = between(285, 980);
        canvas.drawPath(
            Path()
              ..moveTo(10, 1)
              ..lineTo(a + between(4, 44), 395)
              ..lineTo(a, 395)
              ..close(),
            fill([p.sun, p.sky, p.horizon][j % 3]));
      }
      for (var j = 0; j < 6; j++) {
        final t = pow(.6, j).toDouble();
        canvas.drawPath(
            Path()
              ..moveTo(165 * t, 395 * t)
              ..lineTo(187 * t, 395 * t)
              ..lineTo(121 * t, 255 * t)
              ..lineTo(107 * t, 255 * t)
              ..close(),
            fill(p.glow));
      }
      canvas.restore();
    }
    _glow(x, 602, 153, p.glow.withAlpha(180));
  }

  void moonfall() {
    stars();
    sun(center - 70, 316, 186, stripes: false);
    for (var j = 0; j < 3; j++) {
      ridge(
          (u) =>
              438 +
              j * 50 +
              33 * sin(.017 * u + j) +
              .13 * (180 - (u - center).abs()),
          [p.sky, p.far, p.mid][j]);
    }
    void falls(double x, double y, double span) {
      canvas.drawRect(Rect.fromLTWH(x, y, span, 850 - y),
          gradient(y, 840, [p.sun, p.glow, p.sky, p.glow]));
      for (var j = 0; j < (small ? 5 : 36); j++) {
        rect(between(x, x + span), y, between(1, 9), between(100, 842 - y),
            p.sun.withAlpha(88));
      }
    }

    falls(center - 134, 489, 212);
    falls(center + 112, 510, 43);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(center, 0);
      canvas.scale(side, 1);
      for (var j = 0; j < 3; j++) {
        final x = 135 + min(width * .056, 123.0) * j,
            y = 448 - 75 * j + side * 32;
        final color = [p.mid, p.near, p.ink][j];
        canvas.drawPath(
            Path()
              ..moveTo(x, 849)
              ..lineTo(x + 14, 687)
              ..lineTo(x - 8, 625)
              ..lineTo(x + 19, 561)
              ..lineTo(x + 4, y)
              ..lineTo(x + 84, y - 21)
              ..lineTo(x + 127, y - 129)
              ..lineTo(x + 211, y - 107)
              ..lineTo(x + 242, y - 193)
              ..lineTo(width, y - 248)
              ..lineTo(width, 870)
              ..close(),
            fill(color));
        for (var a = x + 18; a < center + 80; a += small ? 27 : 13) {
          final b = y -
              (a - x < 118
                  ? 0
                  : a - x < 240
                      ? 100
                      : 182);
          final h = between(37, 148);
          canvas.drawPath(
              Path()
                ..moveTo(a - 18, b)
                ..lineTo(a, b - h)
                ..lineTo(a + 18, b)
                ..close(),
              fill(color));
        }
      }
      canvas.restore();
    }
    water(798, center, 280);
    _glow(center, 791, 231, p.glow);
    for (var j = 0; j < (small ? 12 : 65); j++) {
      final a = between(-242, 242);
      canvas.drawCircle(Offset(center + a, between(750, 808) + a.abs() * .09),
          between(10, 55), fill(p.glow.withAlpha(41)));
    }
    _forest(
        (u) =>
            660 + 362 * exp(-pow((u - center) / 384, 2)) + 30 * sin(u * .016),
        p.ink,
        146);
  }

  void crossing() {
    final a = center - 201, b = center + 361;
    sun(center + 98, 466, 222);
    ridge((u) => 570 + 30 * sin(.005 * u) + 27 * cos(.013 * u), p.mid);
    water(623, center + 98, 200);
    for (var x = 0.0; x < width; x += between(12, 48)) {
      final z = between(471, 582) + 90 * exp(-pow((x - center) / 201, 2));
      if (z < 625) rect(x, z, between(18, 56), 625 - z, p.near);
      if (!small) rect(x, between(578, 623), between(2, 7), 3, p.sun);
    }
    double cable(double x) {
      if (x < a) return 192 + 220 * (1 - exp((x - a) / 264));
      if (x > b) return 280 + 191 * (1 - exp((b - x) / 341));
      final t = (x - a) / (b - a);
      return 192 + 88 * t + 217 * sin(pi * t);
    }

    double road(double x) => 509 + .04 * (x - center);
    canvas.drawPath(curve(cable), stroke(p.ink, small ? 14 : 10));
    for (var x = 0.0; x < width; x += small ? 56 : 36) {
      _line(x, cable(x), x, road(x), p.ink, small ? 6 : 3);
      if (!small) canvas.drawCircle(Offset(x, road(x) - 17), 4, fill(p.sun));
    }
    _line(0, road(0), width, road(width), p.ink, 32);
    void tower(double x, double y, double scale) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale);
      for (final u in [-36.0, 12.0]) {
        rect(u, 0, 24, 541, p.ink);
        rect(u, 0, 4, 510, p.far);
        canvas.drawCircle(Offset(u + 12, 0), 6, fill(p.sun));
      }
      for (var i = 0; i < 5; i++) {
        rect(-21, 32 + 108.0 * i, 42, 19, p.ink);
      }
      rect(-64, 500, 128, 40, p.ink);
      canvas.restore();
    }

    tower(a, 166, 1);
    tower(b, 254, .78);
    ridge((u) => 988 - (center - u).abs() * .39 + 42 * sin(u * .008), p.ink,
        rough: 8);
  }

  void eclipse() {
    canvas.drawRect(Rect.fromLTRB(0, skyTop, width, 1000),
        gradient(0, 930, [p.ink, p.near, p.mid, p.sky, p.horizon]));
    stars();
    if (!small) {
      for (var i = 0; i < 6; i++) {
        final u = between(0, width), v = between(115, 370);
        canvas.drawPath(
            Path()
              ..moveTo(u, v)
              ..relativeLineTo(180, -121)
              ..lineTo(u + 5, v + 1)
              ..close(),
            fill(p.glow.withAlpha(200)));
      }
    }
    final x = center + between(45, 133);
    _glow(x, 388, 522, p.sky);
    _glow(x, 388, 354, p.horizon);
    _glow(x, 388, 268, p.glow);
    canvas.drawCircle(Offset(x, 388), 247, fill(p.sun));
    canvas.drawCircle(Offset(x - 4, 384), small ? 235 : 240,
        gradient(148, 628, [p.ink, p.ink, p.near]));
    _glow(x - 166, 567, 187, p.glow);
    _glow(x - 166, 567, 95, p.sun);
    canvas.save();
    canvas.translate(x - 166, 567);
    canvas.scale(1, .08);
    _glow(0, 0, 241, p.sun);
    canvas.restore();
    final r = width * 2.35;
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(Offset(center * .78, 740 + r + i * 12), r,
          fill([p.sun, p.horizon, p.far][i]));
    }
    canvas.drawCircle(Offset(center * .78, 790 + r), r,
        gradient(784, 1000, [p.mid, p.near, p.ink]));
    if (!small) {
      for (var j = 0; j < 135; j++) {
        final u = between(0, width);
        rect(u, between(790, 955) + pow(u - center * .78, 2) / (2 * r),
            between(2, 92), between(1, 6), p.sky.withAlpha(53));
      }
    }
  }

  void updraft() {
    sun(center + 276, 420, 146, stripes: false);
    void clouds(double y, Color color) {
      for (var x = -95.0; x < width + 95; x += between(24, 68)) {
        final r = between(60, 138),
            b = y + between(-21, 46) + 58 * sin(.009 * x + y);
        canvas.drawCircle(Offset(x, b), r + 6, fill(p.glow));
        canvas.drawCircle(Offset(x - 5, b + 7), r + 9, fill(color));
        rect(x - r, b, r * 2, 1100 - b, color);
      }
    }

    clouds(625, p.sky);
    clouds(790, p.far);
    clouds(989, p.near);
    void balloon(double x, double y, double scale) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale);
      canvas.drawPath(
          Path()
            ..moveTo(-28, 226)
            ..cubicTo(-53, 169, -163, 104, -163, -28)
            ..arcTo(const Rect.fromLTWH(-163, -191, 326, 326), pi, pi, false)
            ..cubicTo(163, 104, 53, 169, 28, 226)
            ..close(),
          gradient(-190, 222, [p.near, p.mid, p.ink]));
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.scale(side, 1);
        canvas.drawPath(
            Path()
              ..moveTo(0, -191)
              ..cubicTo(123, -187, 173, 17, 10, 225)
              ..lineTo(21, 225)
              ..cubicTo(222, -16, 143, -194, 0, -191),
            fill(p.horizon));
        _line(22, 224, 11, 254, p.ink, 5);
        canvas.restore();
      }
      canvas.drawPath(
          Path()
            ..moveTo(0, -191)
            ..cubicTo(-73, -160, -49, 115, 0, 225)
            ..cubicTo(49, 115, 73, -160, 0, -191),
          fill(p.glow));
      rect(-18, 247, 36, 26, p.ink);
      _glow(0, 223, 56, p.glow);
      canvas.restore();
    }

    balloon(center + 345, 264, .26);
    balloon(center + 113, 453, .47);
    balloon(center - 204, 334, .98);
  }

  void deepCurrent() {
    canvas.drawRect(Rect.fromLTRB(0, skyTop, width, 1000),
        gradient(0, 1000, [p.sky, p.far, p.mid, p.near, p.ink]));
    for (var j = 0; j < (small ? 9 : 25); j++) {
      final x = between(width * .19, width * .66);
      canvas.drawPath(
          Path()
            ..moveTo(x, skyTop)
            ..relativeLineTo(between(2, 63), 0)
            ..lineTo(x - between(99, 380), 780)
            ..close(),
          gradient(0, 780, [p.glow.withAlpha(68), p.glow.withAlpha(0)]));
    }
    stars();
    void jelly(double x, double y, double scale, double angle) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.scale(scale);
      _glow(0, 0, 390, p.sky.withAlpha(200));
      for (var i = 0; i < (small ? 8 : 16); i++) {
        final a = between(-156, 156),
            length = between(216, 602),
            phase = between(0, pi * 2);
        final tendril = Path()..moveTo(a, 32);
        for (var t = 0.0; t < length; t += small ? 24 : 7) {
          tendril.lineTo(
              a * (1 - t / 1020) +
                  (20 + t * .031) * sin(phase + t * .028) +
                  36 * sin(t * .014),
              t + 32);
        }
        canvas.drawPath(
            tendril,
            gradient(0, length,
                [i.isEven ? p.sun : p.glow, p.sky, p.sky.withAlpha(0)])
              ..style = PaintingStyle.stroke
              ..strokeWidth = between(small ? 8 : 2, 14));
      }
      final bell = Path()
        ..moveTo(-204, 28)
        ..cubicTo(-211, -255, 217, -279, 204, 28)
        ..quadraticBezierTo(151, 72, 109, 40)
        ..quadraticBezierTo(52, 87, 0, 46)
        ..quadraticBezierTo(-51, 88, -105, 40)
        ..quadraticBezierTo(-160, 73, -204, 28)
        ..close();
      canvas.drawPath(bell, gradient(-196, 60, [p.sun, p.glow, p.sky, p.far]));
      canvas.drawPath(bell, stroke(p.glow, small ? 10 : 6));
      for (final a in [-175.0, -99.0, 0.0, 99.0, 175.0]) {
        canvas.drawPath(
            Path()
              ..moveTo(0, -186)
              ..quadraticBezierTo(a, -142, a, 38),
            stroke(p.sun.withAlpha(132), 4));
      }
      if (!small) {
        for (var j = 0; j < 24; j++) {
          canvas.drawCircle(Offset(between(-151, 151), between(-82, 18)),
              between(2, 8), fill(p.sun.withAlpha(178)));
        }
      }
      _glow(0, 47, 159, p.glow.withAlpha(159));
      canvas.restore();
    }

    jelly(center - 289, 603, .42, -.22);
    jelly(center + 350, 179, .26, .38);
    jelly(center + 43, 338, 1.08, .22);
    ridge((u) => 996 - (center - u).abs() * .3 + 44 * sin(.018 * u), p.ink,
        rough: 13);
  }
}
