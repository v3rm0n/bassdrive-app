import 'dart:ui' as ui;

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

  test('every landscape can use every palette and paint at both sizes', () {
    final examples = <(Horizon, SunsetPalette), ShowArt>{};
    for (var i = 0; i < 2000; i++) {
      final art = ShowArt.forName('Show $i live on Bassdrive');
      examples[(art.scene, art.palette)] = art;
    }
    expect(examples, hasLength(60));
    for (final art in examples.values) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      HorizonPainter(art, true, 0).paint(canvas, const Size.square(48));
      HorizonPainter(art, false, 44).paint(canvas, const Size(390, 364));
      expect(canvas.getSaveCount(), 1);
      recorder.endRecording().dispose();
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
