import 'dart:convert';
import 'dart:io';

import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/screens/downloads_screen.dart';
import 'package:bassdrive_radio/screens/favourites_screen.dart';
import 'package:bassdrive_radio/screens/listening_stats_screen.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:bassdrive_radio/services/download_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/ui/player/player_hero_cover.dart';
import 'package:bassdrive_radio/widgets/episode_list_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
  });

  testWidgets('Favourites AppBar has no refresh button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FavouritesScreen(
          archive: const {},
          playerService: _IdlePlayer(),
          storageService: storage,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.widgetWithIcon(IconButton, Icons.refresh), findsNothing);
  });

  testWidgets(
      'Favourites combines four visible sorts with search and show filters',
      (tester) async {
    Show? opened;
    final shows = <Show>[];
    for (final (name, show) in [
      ('Alpha', 'Zulu radio'),
      ('Beta', 'Echo radio')
    ]) {
      final episode =
          Episode(name: name, show: show, url: name, encodedUrl: name);
      await storage.addToFavourites(episode.id);
      shows.add(Show(name: show, episodes: [episode]));
    }
    await tester.pumpWidget(MaterialApp(
      home: FavouritesScreen(
        archive: {'Monday': ArchiveDay(day: 'Monday', shows: shows)},
        onOpenShow: (show) => opened = show,
        playerService: _IdlePlayer(),
        storageService: storage,
      ),
    ));
    await tester.pumpAndSettle();
    expect(SortOption.values, hasLength(4));
    for (final (sort, first) in [
      ('Newest', 'Beta'),
      ('Oldest', 'Alpha'),
      ('Title A-Z', 'Alpha'),
      ('Show A-Z', 'Beta'),
    ]) {
      await tester.tap(find.text(sort));
      await tester.pumpAndSettle();
      final other = first == 'Alpha' ? 'Beta' : 'Alpha';
      expect(tester.getTopLeft(find.text(first)).dy,
          lessThan(tester.getTopLeft(find.text(other)).dy));
    }
    final cover = find.byKey(const ValueKey('filter-Zulu radio'));
    for (final target in [
      cover,
      find.widgetWithText(EpisodeListItem, 'Alpha')
    ]) {
      final image =
          find.descendant(of: target, matching: find.byType(PlayerHeroCover));
      expect(tester.widget<PlayerHeroCover>(image).name, 'Zulu radio');
    }
    await tester.longPress(cover);
    await tester.pumpAndSettle();
    expect(opened?.name, 'Zulu radio');
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(find.text('1 saved'), findsOneWidget);
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(find.text('2 saved'), findsOneWidget);
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(find.text('1 saved'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Beta');
    await tester.pumpAndSettle();
    expect(find.text('No matches found'), findsOneWidget);
    await tester.tap(find.text('All shows'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(EpisodeListItem, 'Beta'), findsOneWidget);
    expect(find.widgetWithText(EpisodeListItem, 'Alpha'), findsNothing);
  });

  testWidgets(
      'A single favourite has artwork, recording time and a remove action',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final episode = Episode(
      name: '20261202-173000-Late set',
      show: 'Night shift',
      url: 'mix',
      encodedUrl: 'mix',
    );
    await storage.addToFavourites(episode.id);
    await tester.pumpWidget(MaterialApp(
      home: FavouritesScreen(
        archive: {
          'Wednesday': ArchiveDay(day: 'Wednesday', shows: [
            Show(name: episode.show, episodes: [episode]),
          ]),
        },
        playerService: _IdlePlayer(),
        storageService: storage,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('filter-Night shift')), findsOneWidget);
    expect(
        tester
            .widgetList<PlayerHeroCover>(find.byType(PlayerHeroCover))
            .map((cover) => cover.name),
        [episode.show, episode.show]);
    expect(find.text('Wed, 2 Dec 2026 · 17:30'), findsOneWidget);
    expect(find.byTooltip('Play Late set 2 December 2026'), findsOneWidget);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Download')).dx,
        tester.getTopLeft(find.text('Copy link')).dx);
    await tester.tap(find.text('Remove from favourites'));
    await tester.pumpAndSettle();
    expect(find.text('No favourites yet'), findsOneWidget);
  });

  testWidgets('Listening stats AppBar has no refresh button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: ListeningStatsScreen(storageService: storage)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.widgetWithIcon(IconButton, Icons.refresh), findsNothing);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byTooltip('Reset statistics'), findsOneWidget);
  });

  group('Download deletion', () {
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final downloads = DownloadService();
    late Directory directory;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('bassdrive_screen_');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pathProvider,
        (_) async => directory.path,
      );
      final episodes = [
        for (final name in ['First', 'Second'])
          DownloadedEpisode(
            episodeId: 'https://example.com/$name.mp3',
            episodeName: name,
            showName: 'Test show',
            originalUrl: 'https://example.com/$name.mp3',
            localPath: '${directory.path}/$name.mp3',
            downloadedAt: DateTime(2026, 12, 2),
            fileSize: 1,
          ),
      ];
      for (final episode in episodes) {
        await File(episode.localPath).writeAsBytes([1]);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'downloaded_episodes',
        jsonEncode(episodes.map((episode) => episode.toJson()).toList()),
      );
      await downloads.initialize();
    });

    tearDown(() async {
      await downloads.deleteAllDownloads();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pathProvider,
        null,
      );
      await directory.delete(recursive: true);
    });

    for (final swipe in [false, true]) {
      testWidgets(
        'Single download deletes immediately by ${swipe ? 'swipe' : 'button'} and Delete All prompts',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: DownloadsScreen(
                playerService: _IdlePlayer(),
                storageService: storage,
              ),
            ),
          );
          await tester.pumpAndSettle();

          const episodeId = 'https://example.com/First.mp3';
          final row = find.widgetWithText(Dismissible, 'First');
          expect(row, findsOneWidget);
          await tester.runAsync(() async {
            if (swipe) {
              await tester.fling(row, const Offset(-700, 0), 1500);
            } else {
              await tester.tap(
                find.descendant(
                  of: row,
                  matching: find.byTooltip('Delete download'),
                ),
              );
            }
            await tester.pumpAndSettle();
            // Wait for the queued deletion to finish touching the real file.
            await downloads.evictAutoDownloadsForSpace();
          });
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
          expect(row, findsNothing);
          expect(downloads.downloadedEpisodes, isNot(contains(episodeId)));
          expect(File('${directory.path}/First.mp3').existsSync(), isFalse);
          expect(find.text('Deleted "First"'), findsOneWidget);

          await tester.tap(find.text('Delete All'));
          await tester.pumpAndSettle();
          expect(find.text('Delete All Downloads'), findsOneWidget);
          expect(downloads.downloadedCount, 1);
        },
      );
    }
  });
}

class _IdlePlayer extends ChangeNotifier implements AudioPlayerService {
  @override
  bool get isReconnecting => false;

  @override
  Episode? get currentEpisode => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
