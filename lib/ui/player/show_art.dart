import 'dart:ui';

import '../../models/episode.dart';
import '../../models/show.dart';

enum Horizon {
  coast,
  aurora,
  dunes,
  city,
  canyon,
  orbit,
  relayRidge,
  iceFloe,
  nightDrive,
  moonfall,
  crossing,
  eclipse,
  updraft,
  deepCurrent;

  // New scenes are appended after the six original show covers.
  bool get isOriginal => index < relayRidge.index;
}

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
  const ShowArt._(this.seed, this.scene, this.palette);

  final int seed;
  final Horizon scene;
  final SunsetPalette palette;

  static final _byline = RegExp(r'\s+(?:-|with|(?:[–—]\s+)?hosted\s+by)\s+');

  static int _hash(String text) {
    final hash =
        text.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    return hash ^ (hash >> 17);
  }

  static final _showScenes = Horizon.values.where((h) => h.isOriginal).toList();

  factory ShowArt.forName(String name) {
    final seed = _hash(name.trim().toLowerCase().split(_byline).first);
    // Keep the original six-scene rotation for show covers and live radio.
    final paletteCount = SunsetPalette.values.length;
    return ShowArt._(
        seed,
        _showScenes[(seed ~/ paletteCount) % _showScenes.length],
        SunsetPalette.values[(seed ^ (seed >> 9)) % paletteCount]);
  }

  factory ShowArt.forEpisode(Episode episode,
      {Show? show, bool offlineAlternate = false}) {
    final base = ShowArt.forName(episode.show);
    final seed = _hash(episode.id);
    final preferred = _preferred(episode, base.seed);
    final alternate = show == null
        ? offlineAlternate
        : alternateIds(show).contains(episode.id);
    return ShowArt._(seed, alternate ? _alternate(preferred, seed) : preferred,
        base.palette);
  }

  static Horizon _alternate(Horizon scene, int seed) {
    final step = 1 + seed % (Horizon.values.length - 1);
    return Horizon.values[(scene.index + step) % Horizon.values.length];
  }

  // Cache by archive snapshot, never by the filtered or sorted list on screen.
  static final _alternates = Expando<Set<String>>();
  static Set<String> alternateIds(Show show) =>
      _alternates[show] ??= _assign(show);

  static Set<String> _assign(Show show) {
    final seed = ShowArt.forName(show.name).seed;
    final result = <String>{};
    Horizon? previous;
    // The archive stores newest first. Adding a new release must not move
    // older covers. Only resolve collisions, e.g. two sets on the same day.
    for (final episode in show.episodes.reversed) {
      var scene = _preferred(
          episode,
          episode.show == show.name
              ? seed
              : ShowArt.forName(episode.show).seed);
      if (scene == previous) {
        result.add(episode.id);
        scene = _alternate(scene, _hash(episode.id));
      }
      previous = scene;
    }
    return Set.unmodifiable(result);
  }

  // Downloads and listening history may store the formatted displayName.
  static final _displayDate = RegExp(r'^(\d{4})\.(\d{2})\.(\d{2}) - ');
  static Horizon _preferred(Episode episode, int seed) {
    final date = episode.date;
    final stamp = date == null ? _displayDate.firstMatch(episode.name) : null;
    final day = date != null
        ? DateTime.utc(date.year, date.month, date.day)
        : stamp == null
            ? null
            : DateTime.utc(int.parse(stamp[1]!), int.parse(stamp[2]!),
                int.parse(stamp[3]!));
    final days = day == null
        ? null
        : day.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    // Advancing nine slots per week visits all 14 scenes before repeating.
    final offset = days == null ? _hash(episode.id) : days + 2 * (days ~/ 7);
    return Horizon.values[(seed + offset) % Horizon.values.length];
  }
}
