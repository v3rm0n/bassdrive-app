import 'dart:ui';

enum Horizon { coast, aurora, dunes, city, canyon, orbit }

/// Each palette runs from foreground shadow to the brightest sunlight.
/// These indices are part of the stable assignment for existing shows.
enum SunsetPalette {
  honey(
      Color(0xff141218),
      Color(0xff312226),
      Color(0xff64402c),
      Color(0xffab6324),
      Color(0xffe89d19),
      Color(0xffffce38),
      Color(0xffffe66b),
      Color(0xffffffcf)),
  lagoon(
      Color(0xff090f1d),
      Color(0xff092538),
      Color(0xff0c4e5e),
      Color(0xff158686),
      Color(0xff6abeb0),
      Color(0xffffb278),
      Color(0xffffdc91),
      Color(0xfffff9d6)),
  azure(
      Color(0xff071634),
      Color(0xff102663),
      Color(0xff193e94),
      Color(0xff326acc),
      Color(0xff79bdf0),
      Color(0xffffac97),
      Color(0xffffd1ab),
      Color(0xfffff7dd)),
  ember(
      Color(0xff240d22),
      Color(0xff561125),
      Color(0xff8f1722),
      Color(0xffd23d18),
      Color(0xfffa6120),
      Color(0xffff9827),
      Color(0xffffd648),
      Color(0xfffff7c0)),
  violet(
      Color(0xff100c27),
      Color(0xff221552),
      Color(0xff48267b),
      Color(0xff7540ac),
      Color(0xffae77dd),
      Color(0xfffa98b1),
      Color(0xffffb394),
      Color(0xfffff0bd)),
  sunset(
      Color(0xff170f20),
      Color(0xff381629),
      Color(0xff722034),
      Color(0xffb93138),
      Color(0xffff6d28),
      Color(0xffff9d36),
      Color(0xffffc859),
      Color(0xfffffbd2)),
  twilight(
      Color(0xff080e28),
      Color(0xff141d54),
      Color(0xff233392),
      Color(0xff405cc9),
      Color(0xff858bec),
      Color(0xfff07f88),
      Color(0xffffba82),
      Color(0xfffff3c6)),
  jade(
      Color(0xff071625),
      Color(0xff092c44),
      Color(0xff105167),
      Color(0xff14787c),
      Color(0xff24bba2),
      Color(0xff71e8b1),
      Color(0xffc3ffbb),
      Color(0xfff5ffdd)),
  rose(
      Color(0xff1d1028),
      Color(0xff431240),
      Color(0xff771449),
      Color(0xffb62b62),
      Color(0xfff45c77),
      Color(0xffff917a),
      Color(0xffffba87),
      Color(0xfffff6b8)),
  orchid(
      Color(0xff120d29),
      Color(0xff2a1451),
      Color(0xff53248a),
      Color(0xff9143c1),
      Color(0xffcf75e0),
      Color(0xffffa1be),
      Color(0xffffcebd),
      Color(0xfffff1d2));

  const SunsetPalette(this.ink, this.near, this.mid, this.far, this.sky,
      this.horizon, this.glow, this.sun);

  final Color ink, near, mid, far, sky, horizon, glow, sun;
}

/// Keep the same cover for archive bylines and live metadata. Avoid hashCode
/// and a shared random sequence so order, restarts and platform don't matter.
class ShowArt {
  ShowArt.forName(String name) : seed = _seed(name);

  final int seed;

  static final _byline = RegExp(r'\s+(?:-|with|(?:[–—]\s+)?hosted\s+by)\s+');

  static int _seed(String name) {
    final title = name.trim().toLowerCase().split(_byline).first;
    final hash =
        title.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    return hash ^ (hash >> 17);
  }

  // Separate the scene and palette choices so all 60 pairs are reachable.
  // Fold high and low bits together to vary colors even for short titles
  // or titles that differ by just one trailing character.
  Horizon get scene => Horizon
      .values[(seed ~/ SunsetPalette.values.length) % Horizon.values.length];
  SunsetPalette get palette =>
      SunsetPalette.values[(seed ^ (seed >> 9)) % SunsetPalette.values.length];
}
