import 'dart:ui' show PointerDeviceKind;

import 'package:bassdrive_radio/ui/theme/app_theme_tokens.dart';
import 'package:bassdrive_radio/ui/theme/interaction.dart';
import 'package:bassdrive_radio/utils/theme.dart';
import 'package:bassdrive_radio/widgets/adaptive_navigation.dart';
import 'package:bassdrive_radio/widgets/interactive_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> _pump(WidgetTester tester, Widget content,
    {bool reduceMotion = false}) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.darkTheme,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(
        body: Center(child: SizedBox(width: 240, child: content)),
      ),
    ),
  ));
}

Future<TestGesture> _mouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer();
  addTearDown(mouse.removePointer);
  return mouse;
}

AnimatedContainer _layer(WidgetTester tester, Finder control) =>
    tester.widget<AnimatedContainer>(find
        .descendant(
          of: control,
          matching: find.byWidgetPredicate((w) =>
              w is AnimatedContainer &&
              w.foregroundDecoration is ShapeDecoration),
        )
        .first);

Color? _tint(WidgetTester tester, Finder control) =>
    (_layer(tester, control).decoration! as ShapeDecoration).color;

BorderSide _ring(WidgetTester tester, Finder control) =>
    ((_layer(tester, control).foregroundDecoration! as ShapeDecoration).shape
            as OutlinedBorder)
        .side;

void main() {
  setUpAll(() async {
    AppTheme.darkTheme;
    await GoogleFonts.pendingFonts();
  });

  testWidgets('sidebar hover, press and selection are independent',
      (tester) async {
    var taps = 0;
    await _pump(
        tester,
        Column(mainAxisSize: MainAxisSize.min, children: [
          SidebarAction(
              icon: Icons.radio, label: 'Radio', active: true, onTap: () {}),
          SidebarAction(
              icon: Icons.bookmarks, label: 'Moments', onTap: () => taps++),
        ]));
    final radio = find.widgetWithText(SidebarAction, 'Radio');
    final moments = find.widgetWithText(SidebarAction, 'Moments');
    final original = tester.getRect(moments);
    final mouse = await _mouse(tester);
    await mouse.moveTo(original.center);
    await tester.pumpAndSettle();
    expect(_tint(tester, radio), Colors.transparent);
    expect(_tint(tester, moments), AppColors.hover);
    expect(_layer(tester, moments).duration, const Duration(milliseconds: 140));
    expect((_layer(tester, moments).decoration! as ShapeDecoration).shape,
        InteractionLayer.row);
    await mouse.down(original.center);
    await tester.pumpAndSettle();
    expect(_tint(tester, moments), AppColors.pressed);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(_tint(tester, moments), AppColors.hover);
    await mouse.moveTo(tester.getCenter(radio));
    await tester.pumpAndSettle();
    expect(_tint(tester, moments), Colors.transparent);
    expect(
        tester.widget<Text>(find.text('Radio')).style!.color, AppColors.signal);
    expect(tester.getRect(moments), original);
  });

  testWidgets('nested icon takes hover and focus from the row', (tester) async {
    await _pump(
        tester,
        InteractiveTile(
          title: const Text('A show'),
          onTap: () {},
          trailing:
              IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert)),
        ));
    final row = find.byType(InteractiveTile);
    final icon = find.byType(IconButton);
    final mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(row));
    await tester.pumpAndSettle();
    expect(_tint(tester, row), AppColors.hover);
    await mouse.moveTo(tester.getCenter(icon));
    await tester.pumpAndSettle();
    expect(_tint(tester, row), Colors.transparent);
    expect(_tint(tester, icon), AppColors.hover);
    expect((_layer(tester, icon).decoration! as ShapeDecoration).shape,
        isA<CircleBorder>());
    await mouse.moveTo(tester.getCenter(row));
    await tester.pumpAndSettle();
    expect(_tint(tester, row), AppColors.hover);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_ring(tester, row),
        const BorderSide(color: AppColors.signal, width: 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_ring(tester, row).color, Colors.transparent);
    expect(_ring(tester, icon).color, AppColors.signal);
  });

  testWidgets('disabled controls stay clear and reduced motion skips fades',
      (tester) async {
    await _pump(
        tester, const AppInkWell(onTap: null, child: SizedBox(height: 48)),
        reduceMotion: true);
    final control = find.byType(AppInkWell);
    final mouse = await _mouse(tester);
    await mouse.moveTo(tester.getCenter(control));
    await tester.pump();
    expect(_tint(tester, control), Colors.transparent);
    expect(_layer(tester, control).duration, Duration.zero);
  });
}
