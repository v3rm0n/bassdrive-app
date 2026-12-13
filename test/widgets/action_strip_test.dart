import 'package:bassdrive_radio/utils/theme.dart';
import 'package:bassdrive_radio/widgets/action_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() async {
    AppTheme.darkTheme;
    await GoogleFonts.pendingFonts();
  });

  Widget demo(Widget child, {double width = 360, double scale = 1}) =>
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Center(
            child: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 600),
                textScaler: TextScaler.linear(scale),
              ),
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      );

  testWidgets('live actions share space and keep the count beside Queue',
      (tester) async {
    var saved = 0;
    var opened = 0;
    await tester.pumpWidget(demo(ActionStrip(children: [
      StripAction(
        icon: const Icon(Icons.bookmark_add_outlined),
        label: 'Save moment',
        onPressed: () => saved++,
      ),
      StripAction(
        icon: const Icon(Icons.queue_music_rounded),
        label: 'Queue',
        count: 12,
        onPressed: () => opened++,
      ),
    ])));
    final cells = find.byType(StripAction);
    expect(tester.getSize(cells.first), tester.getSize(cells.last));
    expect(tester.getSize(cells.first).height, greaterThanOrEqualTo(48));
    expect(tester.getCenter(find.text('12')).dx,
        greaterThan(tester.getCenter(find.text('Queue')).dx));
    await tester.tap(find.text('Save moment'));
    await tester.tap(find.text('12'));
    expect((saved, opened), (1, 1));
  });

  testWidgets('narrow episode strips stack icons and reflow at large text',
      (tester) async {
    const strip = ActionStrip(children: [
      StripAction(
          label: 'Favourite',
          icon: Icon(Icons.favorite_border),
          onPressed: null),
      StripAction(
          label: 'Downloaded',
          icon: Icon(Icons.download_done),
          onPressed: null),
      StripAction(
          label: 'Queue',
          icon: Icon(Icons.queue_music),
          count: 0,
          onPressed: null),
    ]);
    await tester.pumpWidget(demo(strip, width: 280));
    expect(find.text('0'), findsNothing);
    expect(tester.getBottomLeft(find.byIcon(Icons.download_done)).dy,
        lessThan(tester.getTopLeft(find.text('Downloaded')).dy));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(demo(strip, width: 280, scale: 2));
    expect(tester.getCenter(find.text('Queue')).dy,
        greaterThan(tester.getCenter(find.text('Downloaded')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact controls have named, independent 48px targets',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(demo(Center(
        child: ActionStrip.compact(children: [
      StripAction(
          label: 'Follow show',
          icon: const Icon(Icons.add),
          onPressed: () => calls++),
      const StripAction(
          label: 'Downloaded',
          icon: Icon(Icons.download_done),
          onPressed: null),
    ]))));
    expect(find.text('Follow show'), findsNothing);
    expect(find.bySemanticsLabel('Follow show'), findsOneWidget);
    for (final name in ['Follow show', 'Downloaded']) {
      final button = find.byTooltip(name);
      expect(tester.getSize(button), const Size.square(48));
      await tester.tap(button);
    }
    expect(calls, 1);
  });

  testWidgets('confirmation fits a narrow dialog with large text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(demo(
      const AlertDialog(
        title: Text('Delete all?'),
        actions: [ConfirmActions(label: 'Delete All')],
      ),
      width: 320,
      scale: 1.8,
    ));
    expect(find.text('Cancel').hitTestable(), findsOneWidget);
    expect(find.text('Delete All').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
