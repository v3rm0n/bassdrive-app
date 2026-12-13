import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/scheduled_show.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/models/show_index.dart';
import 'package:bassdrive_radio/ui/player/player_hero_cover.dart';
import 'package:bassdrive_radio/utils/theme.dart';
import 'package:bassdrive_radio/widgets/broadcast_schedule.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('matchArchiveShow', () {
    final archiveShows = [
      Show(name: 'Trainspotting Sessions - DJ Amnesty', episodes: const []),
      Show(name: 'The Ebb Flow Show - OPTX', episodes: const []),
      Show(name: 'The Dusk Session with Melysma', episodes: const []),
      Show(name: 'Jen Symmetry Live from Minneapolis', episodes: const []),
    ];

    ScheduledShow slot(String name) => ScheduledShow(
          name: name,
          start: DateTime.utc(2026, 12, 3, 13),
          end: DateTime.utc(2026, 12, 3, 15),
        );

    test('matches exact names, host suffixes, punctuation, and leading The',
        () {
      expect(
        matchArchiveShow(slot('Trainspotting Sessions'), archiveShows)?.name,
        'Trainspotting Sessions - DJ Amnesty',
      );
      expect(
        matchArchiveShow(slot('The Ebb & Flow Show'), archiveShows)?.name,
        'The Ebb Flow Show - OPTX',
      );
      expect(
        matchArchiveShow(slot('Dusk Session'), archiveShows)?.name,
        'The Dusk Session with Melysma',
      );
      expect(
        matchArchiveShow(
          slot('Jen Symmetry Live from Minneapolis'),
          archiveShows,
        )?.name,
        'Jen Symmetry Live from Minneapolis',
      );
      expect(
        matchArchiveShow(slot('Unknown Radio Show'), archiveShows),
        isNull,
      );
    });
  });

  group('UpcomingBroadcast', () {
    testWidgets('shows UP NEXT with shared-slot count and triggers onTap',
        (tester) async {
      final now = DateTime(2026, 12, 3, 14, 15);
      var tapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Center(
              child: UpcomingBroadcast(
                clock: () => now,
                onTap: () => tapped++,
                archiveShows: [
                  Show(
                      name: 'The Eastside Sessions - DJ One',
                      episodes: const []),
                ],
                schedule: [
                  ScheduledShow(
                    name: 'Eastside Sessions',
                    start: DateTime(2026, 12, 3, 15, 0),
                    end: DateTime(2026, 12, 3, 17, 0),
                  ),
                  ScheduledShow(
                    name: 'Mod Con Records Show',
                    start: DateTime(2026, 12, 3, 15, 0),
                    end: DateTime(2026, 12, 3, 17, 0),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('UP NEXT'), findsOneWidget);
      expect(find.text('Eastside Sessions +1'), findsOneWidget);
      expect(tester.widget<PlayerHeroCover>(find.byType(PlayerHeroCover)).name,
          'The Eastside Sessions - DJ One');
      expect(find.textContaining('in 45m'), findsOneWidget);

      await tester.tap(find.text('Eastside Sessions +1'));
      expect(tapped, 1);
    });

    testWidgets('falls back to ON AIR when only a live slot remains',
        (tester) async {
      final now = DateTime(2026, 12, 3, 15, 30);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Center(
              child: UpcomingBroadcast(
                clock: () => now,
                schedule: [
                  ScheduledShow(
                    name: 'Final Broadcast',
                    start: DateTime(2026, 12, 3, 15, 0),
                    end: DateTime(2026, 12, 3, 17, 0),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('ON AIR'), findsOneWidget);
      expect(find.text('Final Broadcast'), findsOneWidget);
      expect(find.textContaining('until'), findsOneWidget);
    });

    testWidgets('hides when all scheduled shows have ended', (tester) async {
      final now = DateTime(2026, 12, 3, 20, 0);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: UpcomingBroadcast(
              clock: () => now,
              schedule: [
                ScheduledShow(
                  name: 'Finished Show',
                  start: DateTime(2026, 12, 3, 15, 0),
                  end: DateTime(2026, 12, 3, 17, 0),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Finished Show'), findsNothing);
      expect(find.text('UP NEXT'), findsNothing);
    });
  });

  group('showBroadcastSchedule', () {
    testWidgets('builds rows as they enter and opens the latest archive match',
        (tester) async {
      final now = DateTime(2026, 12, 3, 10);
      const name = 'Morning Warmup';
      final schedule = [
        for (var i = 0; i < 16; i++)
          ScheduledShow(
            name: i == 0 ? name : 'Session $i',
            start: now.add(Duration(hours: i)),
            end: now.add(Duration(hours: i + 1)),
          ),
      ];
      ShowIndex archive() => ShowIndex({
            'Thursday': ArchiveDay(day: 'Thursday', shows: [
              Show(name: name, episodes: const []),
            ]),
          });
      final index = ValueNotifier(archive());
      addTearDown(index.dispose);
      Show? opened;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(),
      ));
      final closed = showBroadcastSchedule(
        tester.element(find.byType(Scaffold)),
        schedule,
        showIndex: index,
        onOpenShow: (show) => opened = show,
        clock: () => now,
      );
      await tester.pump();
      expect(find.byType(PlayerHeroCover), findsNothing);
      await tester.pump(const Duration(milliseconds: 50));
      final entering = find.byType(PlayerHeroCover).evaluate().length;
      expect(entering, greaterThan(0));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerHeroCover).evaluate().length,
          greaterThan(entering));

      final label = tester.widget<Text>(find.text(name));
      index.value = archive();
      await tester.pump();
      expect(tester.widget(find.text(name)), same(label));
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      await closed;
      expect(opened, same(index.value.shows[name]));
    });

    testWidgets(
      'displays live progress, aired/up-next states, day tabs, and actions',
      (tester) async {
        final now = DateTime(2026, 12, 3, 15, 40);
        final archivedShow = Show(
          name: 'Stuck on Mute - Insideman',
          episodes: const [],
        );
        Show? openedShow;
        var tunedLive = 0;

        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        final schedule = [
          ScheduledShow(
            name: 'Morning Warmup',
            location: 'Bristol, UK',
            start: DateTime(2026, 12, 3, 12, 0),
            end: DateTime(2026, 12, 3, 14, 0),
          ),
          ScheduledShow(
            name: 'Live Booth Session',
            location: 'London, UK',
            start: DateTime(2026, 12, 3, 15, 0),
            end: DateTime(2026, 12, 3, 17, 0),
          ),
          ScheduledShow(
            name: 'Stuck on Mute',
            location: 'West London, UK',
            start: DateTime(2026, 12, 3, 17, 0),
            end: DateTime(2026, 12, 3, 19, 0),
          ),
          ScheduledShow(
            name: 'Overnight Express',
            location: 'San Diego, CA',
            url: 'https://www.bassdrive.com/radio/overnight-express',
            start: DateTime(2026, 12, 3, 23, 0),
            end: DateTime(2026, 12, 4, 1, 0),
          ),
          ScheduledShow(
            name: 'Friday Launch',
            location: 'Vienna, Austria',
            start: DateTime(2026, 12, 4, 14, 0),
            end: DateTime(2026, 12, 4, 16, 0),
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showBroadcastSchedule(
                      context,
                      schedule,
                      archiveShows: [archivedShow],
                      followedShowIds: {archivedShow.id},
                      onOpenShow: (show) => openedShow = show,
                      onTuneLive: () => tunedLive++,
                      clock: () => now,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // Header & today's slots
        expect(find.text('Broadcast schedule'), findsOneWidget);
        expect(find.text('TODAY'), findsOneWidget);
        expect(find.text('FRI'), findsOneWidget);
        expect(find.text('4 SHOWS'), findsOneWidget);
        final covers = tester
            .widgetList<PlayerHeroCover>(find.byType(PlayerHeroCover))
            .map((cover) => cover.name);
        expect(covers, contains(archivedShow.name));
        expect(covers, contains('Live Booth Session'));

        // Phases: AIRED, ON AIR NOW with progress bar, UP NEXT with FOLLOWING
        expect(find.text('AIRED'), findsOneWidget);
        expect(find.text('ON AIR NOW'), findsOneWidget);
        expect(find.text('1h 20m left'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text('UP NEXT'), findsOneWidget);
        expect(find.text('in 1h 20m'), findsOneWidget);
        expect(find.text('FOLLOWING'), findsOneWidget);

        // Scroll to bottom of today's list to verify midnight +1d & copy link
        await tester.scrollUntilVisible(
          find.byTooltip('Copy show link'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.byTooltip('Copy show link'));
        await tester.pumpAndSettle();
        expect(find.textContaining('+1d'), findsOneWidget);
        await tester.tap(find.byTooltip('Copy show link'));
        await tester.pumpAndSettle();
        expect(
          copiedText,
          'https://www.bassdrive.com/radio/overnight-express',
        );

        // Switch to Friday tab and verify jump-back ON AIR chip appears
        await tester.tap(find.text('FRI'));
        await tester.pumpAndSettle();
        expect(find.text('Friday Launch'), findsOneWidget);
        expect(
            tester.widget<PlayerHeroCover>(find.byType(PlayerHeroCover)).name,
            'Friday Launch');
        expect(find.text('1 SHOW'), findsOneWidget);
        expect(find.text('ON AIR'), findsOneWidget);

        // Tap ON AIR jump chip to return to Today
        await tester.tap(find.text('ON AIR'));
        await tester.pumpAndSettle();
        expect(find.text('Live Booth Session'), findsOneWidget);

        // Tap Live button on ON AIR show
        await tester.tap(find.text('Live'));
        await tester.pumpAndSettle();
        expect(tunedLive, 1);
        expect(find.text('Broadcast schedule'), findsNothing);

        // Reopen and tap archive-matched show to open its archive page
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stuck on Mute'));
        await tester.pumpAndSettle();
        expect(openedShow?.name, 'Stuck on Mute - Insideman');
      },
    );

    testWidgets('shows styled empty state when no shows remain',
        (tester) async {
      final now = DateTime(2026, 12, 3, 15, 0);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showBroadcastSchedule(
                  context,
                  const [],
                  clock: () => now,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('No schedule available'), findsOneWidget);
    });
  });
}
