import 'dart:ui' as ui;

import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/ui/player/horizon_painter.dart';
import 'package:bassdrive_radio/ui/player/player_hero_cover.dart';
import 'package:bassdrive_radio/ui/player/show_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('live and archive bylines keep the same show artwork', () {
    final art = ShowArt.forName('The Prague Connection');
    expect(art.scene, Horizon.city);
    expect(art.palette, SunsetPalette.sunset);
    for (final name in [
      '  THE PRAGUE CONNECTION  ',
      'The Prague Connection - Blofeld',
      'The Prague Connection with Blofeld',
      'The Prague Connection Hosted by Blofeld',
      'The Prague Connection — hosted by Blofeld',
    ]) {
      expect(ShowArt.forName(name).seed, art.seed, reason: name);
    }
  });

  Episode recording(String name, String id,
          {String show = 'Translation Sound - Rogue State'}) =>
      Episode(name: name, show: show, url: id, encodedUrl: id);

  test(
      'weekly recordings cycle through every scene without changing the show palette',
      () {
    final episodes = [
      for (int i = 0; i < 14; i++)
        recording(
            '[${DateTime.utc(2026, 12, 14 - 7 * i).toIso8601String().substring(0, 10).replaceAll('-', '.')}] Set',
            'id-$i'),
    ];
    final show = Show(name: episodes.first.show, episodes: episodes);
    final original = ShowArt.forName(show.name);
    expect(original.scene, Horizon.orbit);
    expect(original.palette, SunsetPalette.violet);
    final covers = [
      for (final episode in episodes) ShowArt.forEpisode(episode, show: show)
    ];
    expect(covers.map((art) => art.scene), unorderedEquals(Horizon.values));
    expect(covers.map((art) => art.palette), everyElement(original.palette));
    for (final (i, episode) in episodes.indexed) {
      final offline =
          ShowArt.forEpisode(recording(episode.displayName, episode.id));
      expect(offline.scene, covers[i].scene);
      expect(offline.seed, covers[i].seed);
    }
  });

  test(
      'same-day and undated neighbours differ and new releases preserve prior assignments',
      () {
    final episodes = [
      for (int i = 0; i < 32; i++)
        recording(i < 16 ? '20261214-120000-Set $i' : 'Set $i', 'id-$i'),
    ];
    final show = Show(name: episodes.first.show, episodes: episodes);
    final refreshed = Show(name: show.name, episodes: [
      recording('[2026.12.21] New', 'new'),
      ...episodes.map((e) => Episode.fromJson(e.toJson())),
    ]);
    Horizon? previous;
    for (final episode in episodes) {
      final art = ShowArt.forEpisode(episode, show: show);
      expect(art.scene, isNot(previous));
      expect(ShowArt.forEpisode(episode, show: refreshed).scene, art.scene);
      previous = art.scene;
    }
  });

  test('every landscape can use every palette and paint at both sizes', () {
    final examples = <(Horizon, SunsetPalette), ShowArt>{};
    for (var i = 0; i < 2000; i++) {
      final art = ShowArt.forEpisode(
          recording('Set', 'episode-$i', show: 'Show $i live on Bassdrive'));
      examples[(art.scene, art.palette)] = art;
    }
    expect(examples, hasLength(140));
    for (final art in examples.values) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      HorizonPainter(art, true, 0).paint(canvas, const Size.square(48));
      HorizonPainter(art, false, 44).paint(canvas, const Size(390, 364));
      HorizonPainter(art, false, 0).paint(canvas, const Size(620, 180));
      expect(canvas.getSaveCount(), 1);
      recorder.endRecording().dispose();
    }
  });

  test('the star field continues behind the status bar on notched phones',
      () async {
    const inset = 62;
    const size = Size(402, 348);
    final width = size.width.toInt();
    for (final name in ['Full Circle Show - Russ T', 'Translation Sound']) {
      final recorder = ui.PictureRecorder();
      HorizonPainter(ShowArt.forName(name), false, inset.toDouble())
          .paint(Canvas(recorder), size);
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, inset);
      final pixels = (await image.toByteData())!;
      image.dispose();
      picture.dispose();

      // The sky gradient is uniform across a row. Stars should add
      // highlights well above the bottom edge of the safe area.
      var rowsWithStars = 0;
      for (var y = 0; y < inset - 8; y++) {
        final row = y * width * 4;
        final sky = pixels.getUint8(row);
        for (var x = 1; x < width; x++) {
          if (pixels.getUint8(row + x * 4) > sky + 20) {
            rowsWithStars++;
            break;
          }
        }
      }
      expect(rowsWithStars, greaterThan(0), reason: name);
    }
  });

  testWidgets('thumbnail and player share a seed and repaint on layout changes',
      (tester) async {
    Future<HorizonPainter> cover(String name,
        {double? size, double inset = 0}) async {
      await tester.pumpWidget(Center(
        child: PlayerHeroCover(name: name, size: size, topInset: inset),
      ));
      return tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!
          as HorizonPainter;
    }

    final tile = await cover('Dusk - Melysma', size: 48);
    final player = await cover('Dusk');
    expect(player.art.seed, tile.art.seed);
    expect(player.shouldRepaint(tile), isTrue);
    expect(player.shouldRepaint(await cover('Dusk with Melysma')), isFalse);
    expect(player.shouldRepaint(await cover('Dusk', inset: 44)), isTrue);
    expect(player.shouldRepaint(await cover('Rinse N Wash')), isTrue);
  });
}
