import 'package:bassdrive_radio/ui/theme/app_theme_tokens.dart';
import 'package:bassdrive_radio/widgets/adaptive_navigation.dart';
import 'package:bassdrive_radio/widgets/sunset_landscape.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _tabs = [
  NavigationItem(
      icon: Icons.radio, label: 'Radio', index: 0, isProminent: true),
  NavigationItem(icon: Icons.library_music, label: 'Archive', index: 1),
  NavigationItem(icon: Icons.favorite, label: 'Favourites', index: 2),
  NavigationItem(icon: Icons.download, label: 'Downloads', index: 3),
];

Future<void> _pumpNavigation(WidgetTester tester,
    {bool reduceMotion = false, int count = 4}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var selected = 0;
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: StatefulBuilder(
        builder: (context, setState) => AdaptiveNavigation(
          currentIndex: selected,
          onDestinationSelected: (index) => setState(() => selected = index),
          destinations: _tabs.take(count).toList(),
          content: const SizedBox.shrink(),
          isAudioPlaying: true,
          isLiveAudio: true,
          bottomDock: selected == 0 ? null : const SizedBox(height: 60),
        ),
      ),
    ),
  ));
}

void main() {
  testWidgets('sun slides with selection when the mini-player appears',
      (tester) async {
    await _pumpNavigation(tester);
    final sun = find.descendant(
      of: find.byType(SunsetLandscape),
      matching: find.byWidgetPredicate((widget) =>
          widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).shape == BoxShape.circle),
    );
    final radio = find.byIcon(Icons.graphic_eq_rounded);
    final downloads = find.byIcon(Icons.download);
    final start = tester.getCenter(radio).dx;
    final end = tester.getCenter(downloads).dx;
    expect(tester.getCenter(sun).dx, start);
    expect(tester.widget<Icon>(radio).color, AppColors.onSignal);

    await tester.tap(find.text('Downloads'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getCenter(sun).dx, inExclusiveRange(start, end));
    await tester.pumpAndSettle();
    expect(tester.getCenter(sun).dx, end);
    expect(
        tester.getCenter(downloads).dy, lessThan(tester.getCenter(radio).dy));
    expect(tester.widget<Icon>(downloads).color, AppColors.onSignal);
    expect(tester.widget<Icon>(radio).color, AppColors.onAir);
  });

  testWidgets('reduced motion moves the sun immediately on three-tab layouts',
      (tester) async {
    await _pumpNavigation(tester, reduceMotion: true, count: 3);
    await tester.tap(find.text('Favourites'));
    await tester.pump();
    final landscape =
        tester.widget<SunsetLandscape>(find.byType(SunsetLandscape));
    expect(
        landscape.sunCenter, tester.getCenter(find.byIcon(Icons.favorite)).dx);
    expect(tester.widget<Icon>(find.byIcon(Icons.favorite)).color,
        AppColors.onSignal);
  });
}
