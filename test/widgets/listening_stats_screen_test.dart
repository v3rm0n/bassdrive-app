import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/screens/listening_stats_screen.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/ui/theme/app_theme_tokens.dart';
import 'package:bassdrive_radio/widgets/show_list_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final storage = StorageService();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
  });

  Future<void> saveEpisode(
    String id,
    String showName, {
    bool completed = false,
    Duration position = const Duration(minutes: 1),
  }) {
    return storage.saveProgress(
      ListeningProgress(
        episodeId: id,
        episodeName: id,
        showName: showName,
        position: position,
        lastPlayed: DateTime(2026, 12, 2),
        isCompleted: completed,
      ),
    );
  }

  Future<void> openStats(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: ListeningStatsScreen(storageService: storage)),
    );
    await tester.pumpAndSettle();
  }

  Finder countInTile(String label, int count) => find.descendant(
        of: find
            .ancestor(
              of: find.text(label),
              matching: find.byType(Container),
            )
            .first,
        matching: find.text('$count'),
      );

  testWidgets('Archive activity shows zeros and a top shows empty state', (
    tester,
  ) async {
    await openStats(tester, const Size(360, 620));

    expect(countInTile('COMPLETED', 0), findsOneWidget);
    expect(countInTile('IN PROGRESS', 0), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Play archived episodes to see your top shows here.'),
      120,
    );
    expect(find.text('No archived shows tracked yet'), findsOneWidget);
    expect(find.byType(ShowMonogram), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Archive activity counts episodes and ranks the top five shows', (
    tester,
  ) async {
    await saveEpisode('headliner-1', ' Headliner ', completed: true);
    await saveEpisode('headliner-2', 'Headliner');
    await saveEpisode('headliner-3', 'Headliner');
    await saveEpisode('alpha-1', 'alpha', completed: true);
    await saveEpisode('alpha-2', 'alpha');
    await saveEpisode('zulu-1', 'Zulu');
    await saveEpisode('zulu-2', 'Zulu', completed: true);
    await saveEpisode('charlie-1', 'Charlie');
    await saveEpisode('bravo-1', 'bravo', position: Duration.zero);
    await saveEpisode('delta-1', 'delta');
    await saveEpisode('unknown-show-1', '  ');
    await storage.markEpisodeCompleted('headliner-1');
    await storage.markEpisodeCompleted('zulu-1');
    await storage.markEpisodeCompleted('no-progress-record');

    await openStats(tester, const Size(390, 1000));

    expect(countInTile('COMPLETED', 5), findsOneWidget);
    expect(countInTile('IN PROGRESS', 6), findsOneWidget);
    final monograms =
        tester.widgetList<ShowMonogram>(find.byType(ShowMonogram));
    expect(
      monograms.map((monogram) => monogram.name),
      ['Headliner', 'Zulu', 'alpha', 'bravo', 'Charlie'],
    );
    final playedSummaries = tester.widgetList<Text>(
      find.textContaining(RegExp(r'^\d+ played')),
    );
    expect(playedSummaries.map((text) => text.data), [
      '3 played · 1 completed',
      '2 played · 2 completed',
      '2 played · 1 completed',
      '1 played',
      '1 played',
    ]);
    final bars = tester.widgetList<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bars.map((bar) => bar.value), [1, 2 / 3, 2 / 3, 1 / 3, 1 / 3]);
    expect(bars.map((bar) => bar.color), everyElement(AppColors.signal));
    expect(find.text('delta'), findsNothing);
  });

  testWidgets('Reset clears listening time and preserves archive activity', (
    tester,
  ) async {
    await storage.addLiveStreamListeningTime(const Duration(minutes: 2));
    await storage.addArchivesListeningTime(const Duration(minutes: 3));
    await saveEpisode('finished-episode', 'Headliner', completed: true);
    await openStats(tester, const Size(390, 800));

    expect(find.text('5m'), findsWidgets);
    await tester.tap(find.byTooltip('Reset statistics'));
    await tester.pumpAndSettle();
    expect(find.text('Reset listening time?'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('5m'), findsNothing);
    expect(find.text('0m'), findsWidgets);
    expect(countInTile('COMPLETED', 1), findsOneWidget);
    expect(find.text('1 played · 1 completed'), findsOneWidget);
  });
}
