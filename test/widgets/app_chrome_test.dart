import 'dart:async';

import 'package:bassdrive_radio/main.dart';
import 'package:bassdrive_radio/models/api_response.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/models/scheduled_show.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/screens/show_detail_screen.dart';
import 'package:bassdrive_radio/widgets/full_player.dart';
import 'package:bassdrive_radio/services/api_service.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:bassdrive_radio/services/download_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/services/sync/sync_record.dart';
import 'package:bassdrive_radio/ui/player/horizon_painter.dart';
import 'package:bassdrive_radio/ui/player/player_hero_cover.dart';
import 'package:bassdrive_radio/ui/player/show_art.dart';
import 'package:bassdrive_radio/ui/player/shortwave_wordmark.dart';
import 'package:bassdrive_radio/utils/platform_utils.dart';
import 'package:bassdrive_radio/utils/theme.dart';
import 'package:bassdrive_radio/utils/app_safe_area.dart';
import 'package:bassdrive_radio/widgets/adaptive_navigation.dart';
import 'package:bassdrive_radio/widgets/episode_list_item.dart';
import 'package:bassdrive_radio/widgets/mini_player.dart';
import 'package:bassdrive_radio/widgets/show_list_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_player_queue.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().initialize();
  });

  testWidgets(
      'save a live moment, add a note and delete it without interrupting playback',
      (tester) async {
    final player = _FakeAudioPlayerService()
      ..isLive = true
      ..playbackState = PlayerState.playing;
    final data = _archiveResponse({'Monday': 'Saved show'});
    await tester.pumpWidget(
        _archiveTestApp(_RefreshApiService(data, data), player: player));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Save moment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Moment saved'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byTooltip('Save moment'), matching: find.text('Saved')),
        findsOneWidget);
    await tester.tap(find.text('Add note'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextFormField), 'Great track');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Player options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Saved moments'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Great track'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete moment'));
    await tester.pump();
    expect(StorageService().moments, isEmpty);
    expect(player.episodeStarts, 0);
    expect(player.playPauseCalls, 0);
  });

  testWidgets('desktop playback keys work outside search and modifier chords',
      (tester) async {
    PlatformUtils.debugIsDesktopOverride = true;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    final archive = _archiveResponse({'Monday': 'Saved show'});
    final episode = archive.archive['Monday']!.shows.single.episodes.single;
    final player = _FakeAudioPlayerService();
    await tester.pumpWidget(_archiveTestApp(
      _RefreshApiService(archive, archive),
      player: player,
    ));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(player.liveStarts, [archive.live]);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(player.playPauseCalls, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(player.skips, isEmpty);

    player.playbackState = PlayerState.paused;
    await player.playEpisode(episode);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(player.skips, [
      const Duration(seconds: -10),
      const Duration(seconds: 10),
    ]);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(player.volume, closeTo(0.9, 0.001));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(player.isMuted, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(player.volume, 1.0);
    expect(player.isMuted, isFalse);

    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.altLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyUpEvent(modifier);
      expect(player.isMuted, isFalse);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    expect(player.liveStarts, [archive.live, archive.live]);
    await player.playEpisode(episode);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Archive'), findsOneWidget);
    await tester.tap(find.byTooltip('Search shows and episodes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Saved mix');
    await tester.pumpAndSettle();
    expect(find.text('Saved mix'), findsOneWidget);
    for (final shortcut in [
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.keyM,
      LogicalKeyboardKey.keyL,
    ]) {
      await tester.sendKeyEvent(shortcut);
    }
    expect(player.playPauseCalls, 1);
    expect(player.skips, hasLength(2));
    expect(player.volume, 1.0);
    expect(player.isMuted, isFalse);
    expect(player.liveStarts, hasLength(2));
    expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Saved mix');
  });

  for (final archived in [true, false]) {
    testWidgets(
        'player subtitle opens the ${archived ? 'matched' : 'fallback'} show',
        (tester) async {
      final archive = _archiveResponse({'Monday': 'Saved show'});
      final show = archive.archive['Monday']!.shows.single;
      final episode = archived
          ? show.episodes.single
          : _archiveEpisode('Older mix', 'Older show', 'older');
      final expectedEpisodes = archived ? show.episodes : [episode];
      final player = _FakeAudioPlayerService();
      await player.playEpisode(episode);
      await tester.pumpWidget(_archiveTestApp(
        _RefreshApiService(archive, archive),
        player: player,
      ));
      await tester.pumpAndSettle();

      final subtitle = find.byTooltip('Open show archive');
      await tester.ensureVisible(subtitle);
      await tester.tap(subtitle);
      await tester.pumpAndSettle();
      final detail =
          tester.widget<ShowDetailScreen>(find.byType(ShowDetailScreen));
      expect(detail.show.name, episode.show);
      expect(detail.show.episodes, expectedEpisodes);

      if (archived) {
        PlatformUtils.debugIsDesktopOverride = true;
        addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
        expect(player.isMuted, isTrue);
        await tester.enterText(find.byType(TextField), 'Saved');
        await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
        expect(player.isMuted, isTrue);
      }
    });
  }

  for (final completed in [false, true]) {
    testWidgets(
        'HomeScreen ${completed ? 'skips completed' : 'restores paused'} episodes',
        (tester) async {
      final episode = _archiveResponse({'Monday': 'Saved show'})
          .archive['Monday']!
          .shows
          .single
          .episodes
          .single;
      final storage = StorageService();
      final lastPlayed = DateTime.utc(2026, 12, 1);
      await storage.saveLastPlayedEpisode(episode);
      await storage.saveProgress(_progressFor(episode, lastPlayed));
      if (completed) await storage.markEpisodeCompleted(episode.id);
      final player = AudioPlayerService(player: _IdleAudioBackend());
      addTearDown(player.dispose);

      await tester
          .pumpWidget(_archiveTestApp(_FailingApiService(), player: player));
      await tester.pumpAndSettle();

      if (completed) {
        expect(player.state, PlayerState.idle);
        expect(player.currentEpisode, isNull);
        expect(await storage.getLastPlayedEpisode(), isNull);
        expect(find.byType(FullPlayer), findsNothing);
      } else {
        expect(player.state, PlayerState.paused);
        expect(player.currentEpisode?.id, episode.id);
        expect(player.position, const Duration(minutes: 12));
        expect(player.duration, const Duration(minutes: 58));
        expect(find.text(episode.title.toUpperCase()), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        expect((await storage.getProgress(episode.id))?.lastPlayed, lastPlayed);
      }
    });
  }

  testWidgets(
      'same-day artwork survives filtering, playback and an offline restart',
      (tester) async {
    const name = 'Night shift';
    final first = _archiveEpisode('20261201-010000-Part one', name, 'a');
    final second = _archiveEpisode('20261201-020000-Part two', name, 'b');
    final data = ApiResponse(live: 'https://example.com/live', archive: {
      'Tuesday': ArchiveDay(day: 'Tuesday', shows: [
        Show(name: name, episodes: [second, first]),
      ]),
    });
    final storage = StorageService();
    await storage.addToFavourites(second.id);
    final player = _FakeAudioPlayerService()
      ..duration = const Duration(hours: 1);
    await tester.pumpWidget(
        _archiveTestApp(_RefreshApiService(data, data), player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();

    List<Horizon> scenes(Episode episode) {
      final covers = find.byWidgetPredicate(
          (w) => w is PlayerHeroCover && w.episode?.id == episode.id);
      final paintings = tester.widgetList<CustomPaint>(
          find.descendant(of: covers, matching: find.byType(CustomPaint)));
      return paintings
          .map((w) => (w.painter as HorizonPainter).art.scene)
          .toList();
    }

    final scene = scenes(second).single;
    expect(scene, isNot(scenes(first).single));
    expect(scene, isNot(ShowArt.forEpisode(second).scene));
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(scenes(second), [scene]);
    await player.playEpisode(second);
    await tester.pumpAndSettle();
    expect(scenes(second), [scene, scene]);
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(scenes(second), [scene]);

    await tester.pumpWidget(const SizedBox.shrink());
    await storage.initialize();
    final offline = _archiveEpisode(second.displayName, name, 'b');
    await tester.pumpWidget(
        Center(child: PlayerHeroCover(name: name, episode: offline, size: 48)));
    expect(scenes(offline), [scene]);
  });

  testWidgets(
      'played status follows the exact recording across archive and favourites',
      (tester) async {
    final storage = StorageService();
    const name = 'Night shift';
    final older = _archiveEpisode('[2026.11.01] Older', name, 'old');
    final newer = _archiveEpisode('[2026.11.08] Newer', name, 'new');
    final data = ApiResponse(live: 'https://example.com/live', archive: {
      'Monday': ArchiveDay(day: 'Monday', shows: [
        Show(name: name, episodes: [older, newer]),
      ]),
    });
    await storage.markEpisodeCompleted(older.id);
    await storage.addToFavourites(older.id);
    final player = _FakeAudioPlayerService()
      ..duration = const Duration(hours: 1);
    await tester.pumpWidget(
        _archiveTestApp(_RefreshApiService(data, data), player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Latest played'), findsNothing);
    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Played'), findsOneWidget);
    final row = find.ancestor(
        of: find.byTooltip('Played'), matching: find.byType(ShowListItem));
    expect(tester.widget<ShowListItem>(row).recording?.id, older.id);
    final artwork = tester.getRect(
        find.descendant(of: row, matching: find.byType(PlayerHeroCover)));
    expect(find.text('PLAYED'), findsOneWidget);
    final mark = tester.getRect(find.byType(PlayedWordmark));
    expect(mark.top, greaterThan(artwork.center.dy));
    expect(artwork.contains(mark.topLeft), isTrue);
    expect(mark.right, lessThanOrEqualTo(artwork.right));
    expect(mark.bottom, lessThanOrEqualTo(artwork.bottom));
    final firstRow = find.byType(ShowListItem).first;
    final originalBounds = tester.getRect(firstRow);
    await tester.tap(find.byTooltip('More options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as played'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Played'), findsNWidgets(2));
    expect(tester.getRect(firstRow), originalBounds);
    expect(player.episodeStarts, 0);
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(EpisodeListItem),
            matching: find.byTooltip('Played')),
        findsOneWidget);
    await player.playEpisode(older);
    player.emitPosition(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(EpisodeListItem),
            matching: find.byTooltip('Played')),
        findsOneWidget);
    expect(find.byTooltip('Played'), findsNWidgets(2));
    expect(find.byType(PlayedWordmark), findsNWidgets(2));
    expect(find.textContaining('% played'), findsNothing);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as unplayed'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Played'), findsNothing);
    expect(find.byType(PlayedWordmark), findsNothing);
    expect(await storage.getProgress(older.id), isNull);
    expect(await storage.isEpisodeCompleted(newer.id), isTrue);
    expect(player.position, const Duration(minutes: 5));
    expect(player.queue, isEmpty);
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Player options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as played'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Played'), findsOneWidget);
    expect(find.byType(PlayedWordmark), findsOneWidget);
    expect(player.episodeStarts, 1);
  });

  testWidgets('imported completion and reset refresh the row and shelf',
      (tester) async {
    final storage = StorageService();
    final archive = _archiveResponse({'Friday': 'Followed'});
    final mix = archive.archive['Friday']!.shows.single.episodes.single;
    await storage.followShow(mix.show);
    await storage.saveProgress(_progressFor(mix, DateTime.now()));
    await storage.linkSync('test', []);
    final state = storage.syncState!;
    final timestamp = state.records['progress:${mix.id}']!.changedAt + 1;
    await tester.pumpWidget(
      _archiveTestApp(_RefreshApiService(archive, archive)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Following'));
    await tester.pumpAndSettle();
    expect(find.text('CONTINUE LISTENING'), findsOneWidget);
    expect(find.textContaining('% played'), findsOneWidget);
    await storage.mergeSync(state.device, {
      'relay': [
        SyncRecord(SyncField.completed, mix.id, true, timestamp,
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
      ],
    }, {
      'relay'
    });
    await tester.pumpAndSettle();
    expect(find.text('CONTINUE LISTENING'), findsNothing);
    expect(find.byTooltip('Played'), findsOneWidget);
    await storage.mergeSync(state.device, {
      'relay': [
        SyncRecord(SyncField.progressReset, '', true, timestamp + 1,
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
      ],
    }, {
      'relay'
    });
    await tester.pumpAndSettle();
    expect(find.byTooltip('Played'), findsNothing);
    expect(find.text('CONTINUE LISTENING'), findsNothing);
  });

  testWidgets('Archive shelf shows recent unfinished episodes and opens Radio',
      (tester) async {
    final storage = StorageService();
    final archive = _archiveResponse({
      'Monday': 'Current episode',
      'Tuesday': 'Finished episode',
      'Wednesday': 'Unstarted episode',
    });
    final recent = archive.archive['Monday']!.shows.single.episodes.single;
    final completed = archive.archive['Tuesday']!.shows.single.episodes.single;
    final unstarted =
        archive.archive['Wednesday']!.shows.single.episodes.single;
    final older = Episode(
      name: 'Older episode',
      show: 'Retired show',
      url: 'https://example.com/older.mp3',
      encodedUrl: 'https://example.com/older.mp3',
    );
    final player = _FakeAudioPlayerService();
    final api = _RefreshApiService(archive, archive);

    await storage.saveProgress(_progressFor(recent, DateTime.utc(2026, 12, 2))
        .copyWith(episodeName: 'Old metadata'));
    await storage.saveProgress(_progressFor(older, DateTime.utc(2026, 12, 1)));
    await storage
        .saveProgress(_progressFor(completed, DateTime.utc(2026, 12, 3)));
    await storage.markEpisodeCompleted(completed.id);
    await storage.saveProgress(
        _progressFor(unstarted, DateTime.utc(2026, 12, 4))
            .copyWith(position: Duration.zero));

    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();

    final shelf = find.text('CONTINUE LISTENING');
    final recentCard = find.text(recent.title);
    final olderCard = find.text(older.title);
    expect(shelf, findsOneWidget);
    expect(tester.getTopLeft(recentCard).dx,
        lessThan(tester.getTopLeft(olderCard).dx));
    expect(find.text('12:00 / 58:00'), findsNWidgets(2));
    expect(find.text(completed.title), findsNothing);
    expect(find.text(unstarted.title), findsNothing);
    expect(find.text('Old metadata'), findsNothing);

    await tester.tap(find.byTooltip('Search shows and episodes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Current');
    await tester.pumpAndSettle();
    expect(shelf, findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(shelf, findsOneWidget);

    await storage.markEpisodeCompleted(recent.id);
    await tester.pumpAndSettle();
    expect(recentCard, findsNothing);
    expect(olderCard, findsOneWidget);

    await tester.tap(olderCard);
    await tester.pumpAndSettle();
    expect(player.episodeStarts, 1);
    expect(player.currentEpisode?.toJson(), older.toJson());
    expect(
        tester
            .widget<AdaptiveNavigation>(find.byType(AdaptiveNavigation))
            .currentIndex,
        0);
    expect(find.byType(FullPlayer), findsOneWidget);

    await storage.clearProgress(older.id);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(shelf, findsNothing);
  });

  testWidgets('HomeScreen loading state uses status copy', (
    tester,
  ) async {
    final pendingApi = _PendingApiService();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: pendingApi,
          playerService: _FakeAudioPlayerService(),
          storageService: StorageService(),
        ),
      ),
    );

    expect(find.text('Tuning in'), findsOneWidget);
    expect(
        find.text('Loading the live stream and show archive.'), findsOneWidget);
    expect(find.byType(FullPlayer), findsNothing);
    if (DownloadService.isSupported) {
      await tester.tap(find.text('Downloads'));
      await tester.pumpAndSettle();
      expect(find.text('No Downloads'), findsOneWidget);
      final autoCache = find.text('Auto-cache played episodes');
      expect(StorageService().autoDownloadEnabled, isFalse);
      await tester.tap(autoCache);
      await tester.pumpAndSettle();
      expect(StorageService().autoDownloadEnabled, isTrue);
    }
    await tester.pumpWidget(const SizedBox());
    pendingApi._completer.completeError(Exception('late response'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Radio retries the connection and supports offline playback', (
    tester,
  ) async {
    final failingApi = _FailingApiService();
    final player = _FakeAudioPlayerService();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: failingApi,
          playerService: player,
          storageService: StorageService(),
        ),
      ),
    );

    await tester.pump();

    expect(find.text("Can't reach Bassdrive"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(failingApi.fetchCallCount, 2);
    if (DownloadService.isSupported) {
      await tester.tap(find.text('Downloads'));
      await tester.pumpAndSettle();
      expect(find.text('No Downloads'), findsOneWidget);
      await tester.tap(find.text('Radio'));
      await tester.pumpAndSettle();
      expect(find.text("Can't reach Bassdrive"), findsOneWidget);
    }

    await player.playEpisode(Episode(
      name: 'Offline mix',
      show: 'Night shift',
      url: 'https://example.com/offline',
      encodedUrl: 'https://example.com/offline',
    ));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsOneWidget);
    expect(find.text('OFFLINE MIX'), findsOneWidget);
    expect(find.text("Can't reach Bassdrive"), findsNothing);
    expect(find.text('Switch to live'), findsNothing);
  });

  testWidgets('Radio shows and refreshes live metadata', (tester) async {
    final api = _PendingApiService()
      ..nowPlaying = 'First show - hosted by DJ A';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: HomeScreen(
        apiService: api,
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
      ),
    ));
    expect(find.text('Tuning in'), findsOneWidget);
    api._completer.complete(
      ApiResponse(live: 'https://example.com/live', archive: {}),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsOneWidget);
    expect(find.text('FIRST SHOW'), findsOneWidget);
    expect(find.text('Hosted by DJ A'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();
    expect(find.text('FIRST SHOW'), findsOneWidget);
    expect(find.text('Hosted by DJ A'), findsOneWidget);

    api.nowPlaying = 'Next show - hosted by DJ B';
    await tester.pump(const Duration(minutes: 2));
    expect(find.text('NEXT SHOW'), findsOneWidget);
    expect(find.text('Hosted by DJ B'), findsOneWidget);

    api.nowPlaying = null;
    await tester.pump(const Duration(minutes: 2));
    expect(
        find.text('Worldwide drum & bass, around the clock'), findsOneWidget);
  });

  testWidgets('FullPlayer and MiniPlayer show ICY updates before the next poll',
      (tester) async {
    final api = _PendingApiService()..nowPlaying = 'Scheduled show';
    final player = _FakeAudioPlayerService();
    addTearDown(player.dispose);
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    api._completer.complete(_archiveResponse({'Monday': 'Monday show'}));
    await tester.pumpAndSettle();
    await player.playLiveStream('https://example.com/live');
    await tester.pump();
    expect(find.text('SCHEDULED SHOW'), findsOneWidget);

    player.emitIcyTitle('First live mix');
    await tester.pump();
    expect(find.text('FIRST LIVE MIX'), findsOneWidget);

    await tester.tap(find.text('Archive'));
    await tester.pump();
    expect(find.text('Bassdrive Live · First live mix'), findsOneWidget);

    player.emitIcyTitle('Next live mix');
    await tester.pump();
    expect(find.text('Bassdrive Live · Next live mix'), findsOneWidget);

    player.emitIcyTitle(null);
    await tester.pump();
    expect(find.text('Bassdrive Live · Scheduled show'), findsOneWidget);
  });

  testWidgets('FullPlayer and MiniPlayer show live reconnect status',
      (tester) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    addTearDown(player.dispose);
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    api._completer.complete(_archiveResponse({'Monday': 'Monday show'}));
    await tester.pumpAndSettle();
    await player.playLiveStream('https://example.com/live');

    player.emitReconnecting(true);
    await tester.pump();
    expect(find.text('Reconnecting…'), findsOneWidget);

    await tester.tap(find.text('Archive'));
    await tester.pump();
    expect(find.text('RECONNECTING'), findsOneWidget);

    player.emitReconnecting(false);
    await tester.pump();
    expect(find.text('RECONNECTING'), findsNothing);
  });

  testWidgets('Offline startup shows saved Archive and Favourites', (
    tester,
  ) async {
    final api = _FailingApiService();
    final storage = StorageService();
    final cached = _archiveResponse({'Monday': 'Saved show'});
    final episode = cached.archive['Monday']!.shows.single.episodes.single;
    await storage.saveCachedArchive(cached);
    await storage.addToFavourites(episode.id);

    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    expect(api.fetchCallCount, 1);
    expect(find.text("Can't reach Bassdrive"), findsNothing);

    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('Saved show'), findsOneWidget);

    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text(episode.title), findsOneWidget);
    expect(find.text("Can't reach Bassdrive"), findsNothing);
  });

  testWidgets('Startup shows the cache while fetching and saves fresh data', (
    tester,
  ) async {
    final api = _PendingApiService();
    final storage = StorageService();
    final player = _FakeAudioPlayerService();
    final cached = _archiveResponse(
      {'Monday': 'Saved Monday', 'Friday': 'Saved Friday'},
      live: 'https://example.com/cached-live',
    );
    await storage.saveCachedArchive(cached);

    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    expect(player.registeredLiveStreamUrl, cached.live);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fri'));
    await tester.pumpAndSettle();
    expect(find.text('Saved Friday'), findsOneWidget);

    final fresh = _archiveResponse({
      'Friday': 'Fresh Friday',
      'Monday': 'Fresh Monday',
    });
    api._completer.complete(fresh);
    await tester.pumpAndSettle();
    expect(player.registeredLiveStreamUrl, fresh.live);
    expect(find.text('Fresh Friday'), findsOneWidget);
    expect(find.text('Saved Friday'), findsNothing);
    await (await SharedPreferences.getInstance()).reload();
    final saved = await storage.getCachedArchive();
    expect(saved?.toJson(), fresh.toJson());
    expect(saved?.days, fresh.days);
  });

  testWidgets('Fresh hourly cache skips API fetch until TTL expires', (
    tester,
  ) async {
    final storage = StorageService();
    final now = DateTime.utc(2026, 12, 3, 6, 30);
    final cached = _archiveResponse({'Monday': 'Cached Monday'});
    await storage.saveCachedArchive(
      cached,
      fetchedAt: DateTime.utc(2026, 12, 3, 6, 0),
    );

    final freshApi = _RefreshApiService(
      _archiveResponse({'Monday': 'Fresh Monday'}),
      _archiveResponse({'Monday': 'Refreshed Monday'}),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: freshApi,
          playerService: _FakeAudioPlayerService(),
          storageService: storage,
          now: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(freshApi.fetchCallCount, 0);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('Cached Monday'), findsOneWidget);

    // Once an hour has passed, startup refreshes from the API.
    final staleApi = _RefreshApiService(
      _archiveResponse({'Monday': 'Fresh Monday'}),
      _archiveResponse({'Monday': 'Refreshed Monday'}),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          key: UniqueKey(),
          apiService: staleApi,
          playerService: _FakeAudioPlayerService(),
          storageService: storage,
          now: () => DateTime.utc(2026, 12, 3, 7, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(staleApi.fetchCallCount, 1);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('Fresh Monday'), findsOneWidget);
  });

  testWidgets('Friday launch requests Friday first', (tester) async {
    final friday = DateTime.utc(2026, 12, 4);
    final api = _V2ProgressiveApiService(updated: friday, days: {
      for (final day in ['Monday', 'Friday'])
        day: ArchiveDay(day: day, shows: []),
    });
    await tester.pumpWidget(_archiveTestApp(api, now: friday));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Friday']);
  });

  testWidgets('v2 API loads Radio first, fetches days on demand and retries', (
    tester,
  ) async {
    final storage = StorageService();
    final mondayShow = Show(
      name: 'Monday Beats',
      episodes: [
        Episode(
          name: '[2026.12.01] Opening',
          show: 'Monday Beats',
          url: 'https://example.com/monday.mp3',
          encodedUrl: 'https://example.com/monday.mp3',
        ),
      ],
    );
    final fridayShow = Show(
      name: 'Friday Bass',
      episodes: [
        Episode(
          name: '[2026.12.02] Guest Mix',
          show: 'Friday Bass',
          url: 'https://example.com/friday.mp3',
          encodedUrl: 'https://example.com/friday.mp3',
        ),
      ],
    );
    final api = _V2ProgressiveApiService(
      updated: DateTime.utc(2026, 12, 3, 5),
      days: {
        'Monday': ArchiveDay(day: 'Monday', shows: [mondayShow]),
        'Friday': ArchiveDay(day: 'Friday', shows: [fridayShow]),
      },
      failingDaysOnce: {'Friday'},
    );

    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();

    // First load shows Radio immediately without fetching any archive days.
    expect(find.byType(FullPlayer), findsOneWidget);
    expect(api.manifestCalls, 1);
    expect(api.dayFetchCalls, isEmpty);

    // Opening Archive fetches only the active day tab (Monday, since today is
    // not in the two-day test manifest and ArchiveScreen falls back to index 1).
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday']);
    expect(find.text('Monday Beats'), findsOneWidget);

    // Switching to Friday fetches Friday on demand; first attempt fails and
    // offers a retry button that recovers cleanly.
    await tester.tap(find.text('Fri'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday', 'Friday']);
    expect(find.text('Could not load Friday archive'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday', 'Friday', 'Friday']);
    expect(find.text('Friday Bass'), findsOneWidget);

    // Both days are persisted in the cache.
    final cached = await storage.getCachedArchive();
    expect(cached?.archive.keys.toList(), ['Monday', 'Friday']);
  });

  for (final scenario in [
    'manifest first',
    'day first',
    'new version',
    'empty',
  ]) {
    testWidgets('pending Friday survives refresh: $scenario', (tester) async {
      final api = _ControlledApi();
      final storage = StorageService();
      final version = DateTime.utc(2020);
      final empty = scenario == 'empty';
      final changed = scenario == 'new version';
      final urls = {
        if (!empty) 'Monday': 'https://example.com/monday',
        'Friday': 'https://example.com/friday',
      };
      await storage.saveCachedArchive(ApiResponse(
        live: 'https://example.com/live',
        archiveDayUrls: urls,
        updated: version,
        archive: empty ? {} : _archiveResponse({'Monday': 'Saved'}).archive,
      ));
      await tester.pumpWidget(_archiveTestApp(api));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Fri'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.days.keys, ['Friday']);
      final requests = api.days['Friday']!;
      final friday =
          _archiveResponse({'Friday': 'Friday mix'}).archive['Friday']!;
      if (scenario == 'day first') {
        requests.single.complete(friday);
        await tester.pump();
      }
      api.manifest.complete(ApiResponse(
        live: 'https://example.com/live',
        archiveDayUrls: urls,
        updated: changed ? DateTime.utc(2021) : version,
        archive: const {},
      ));
      await tester.pump();
      await tester.pump();
      expect(requests, hasLength(changed ? 2 : 1));
      if (changed) {
        requests.first.complete(
          _archiveResponse({'Friday': 'Stale'}).archive['Friday']!,
        );
        await tester.pump();
        expect(find.text('Stale'), findsNothing);
      }
      if (!requests.last.isCompleted) requests.last.complete(friday);
      await tester.pumpAndSettle();
      expect(find.text('Friday mix'), findsOneWidget);
      final saved = (await storage.getCachedArchive())!;
      expect(saved.archive['Friday']!.shows.single.name, 'Friday mix');
      expect(saved.archive.containsKey('Monday'), !empty && !changed);
    });
  }

  testWidgets('a new stream supersedes the cached metadata poll',
      (tester) async {
    final api = _ControlledApi()..deferPolls = true;
    final player = _FakeAudioPlayerService();
    await StorageService().saveCachedArchive(
      _archiveResponse({'Monday': 'Saved'}, live: 'https://example.com/old'),
    );
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    expect(api.polls, 1);
    api.manifest.complete(_archiveResponse({'Monday': 'Fresh'}));
    await tester.pumpAndSettle();
    expect(api.polls, 2);
    api.pendingPolls.last.complete('Current title');
    await tester.pump();
    api.pendingPolls.first.complete('Obsolete title');
    await tester.pumpAndSettle();
    expect(player.liveNowPlaying, 'Current title');
    await tester.pump(const Duration(minutes: 2));
    expect(api.polls, 3);
    api.pendingPolls.last.complete('Next title');
    await tester.pumpAndSettle();
    expect(player.liveNowPlaying, 'Next title');
  });

  for (final following in [true, false]) {
    final tab = following ? 'Following' : 'Favourites';
    testWidgets('$tab loads missing days when the first synced item arrives',
        (tester) async {
      final storage = StorageService();
      await storage.linkSync('test', []);
      final days =
          _archiveResponse({'Monday': 'First', 'Friday': 'Late'}).archive;
      final mix = days['Friday']!.shows.single.episodes.single;
      final api = _V2ProgressiveApiService(
        updated: DateTime.utc(2026, 12, 3),
        days: days,
        failingDaysOnce: {'Friday'},
      );
      await tester.pumpWidget(_archiveTestApp(api));
      await tester.pumpAndSettle();
      if (following) {
        await tester.tap(find.text('Archive'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(api.dayFetchCalls, isNot(contains('Friday')));
      await storage.mergeSync(storage.syncState!.device, {
        'relay': [
          SyncRecord(
              following ? SyncField.followedShow : SyncField.favourite,
              following ? mix.show : mix.id,
              true,
              123000,
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
        ],
      }, {
        'relay'
      });
      await tester.pumpAndSettle();
      expect(api.dayFetchCalls, ['Monday', 'Friday']);
      expect(find.text('Retry missing days'), findsOneWidget);
      await tester.tap(find.text('Retry missing days'));
      await tester.pumpAndSettle();
      expect(api.dayFetchCalls, ['Monday', 'Friday', 'Friday']);
      expect(
          tester
              .widget<EpisodeListItem>(find.byType(EpisodeListItem))
              .episode
              .id,
          mix.id);
    });
  }

  testWidgets('offstage Following defers new archive requests until visible',
      (tester) async {
    final api = _V2ProgressiveApiService(
      updated: DateTime.utc(2026, 12, 3),
      days: _archiveResponse({'Monday': 'Early', 'Friday': 'Late'}).archive,
    );
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    for (final tab in ['Archive', 'Following', 'Radio']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }
    await StorageService().followShow('Late');
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday']);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday', 'Friday']);
    expect(find.byKey(const ValueKey('filter-Late')), findsOneWidget);
  });

  testWidgets(
      'search keeps partial results visible while retrying missing days',
      (tester) async {
    final api = _V2ProgressiveApiService(
      updated: DateTime.utc(2026, 12, 3),
      days: _archiveResponse({'Monday': 'Early', 'Friday': 'Late'}).archive,
      failingDaysOnce: {'Friday'},
    );
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search shows and episodes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'mix');
    await tester.pumpAndSettle();
    expect(find.byType(EpisodeListItem), findsOneWidget);
    await tester.tap(find.text('Retry missing days'));
    await tester.pumpAndSettle();
    expect(find.byType(EpisodeListItem), findsNWidgets(2));
    expect(api.dayFetchCalls, ['Monday', 'Friday', 'Friday']);
    expect(find.text('Retry missing days'), findsNothing);
  });

  testWidgets('Radio plays while the optional schedule is pending',
      (tester) async {
    final api = _ControlledApi();
    final player = _FakeAudioPlayerService();
    api.manifest.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      scheduleUrl: 'https://example.com/schedule',
    ));
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    expect(api.scheduleCalls, 1);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(player.liveStarts, ['https://example.com/live']);
    expect(api.days, isEmpty);
    api.schedule.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(player.registeredLiveStreamUrl, player.liveStarts.single);
  });

  testWidgets('an older schedule cannot overwrite a refreshed schedule',
      (tester) async {
    final api = _ControlledApi();
    final pending = api.schedule;
    api.manifest.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: _archiveResponse({'Friday': 'Show'}).archive,
      scheduleUrl: 'https://example.com/schedule',
    ));
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    api.schedule = Completer<List<ScheduledShow>>();
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    expect(api.scheduleCalls, 2);
    final start = DateTime.now().add(const Duration(hours: 1));
    api.schedule.complete([
      ScheduledShow(
          name: 'New', start: start, end: start.add(const Duration(hours: 1))),
    ]);
    await tester.pumpAndSettle();
    pending.complete([]);
    await tester.pumpAndSettle();
    final saved = (await StorageService().getCachedArchive())!;
    expect(saved.schedule.single.name, 'New');
  });

  testWidgets('cached radio polls through failed refresh and keeps slots',
      (tester) async {
    final api = _ControlledApi();
    final player = _FakeAudioPlayerService();
    final start = DateTime.now().add(const Duration(hours: 1));
    await StorageService().saveCachedArchive(ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      schedule: [
        ScheduledShow(
            name: 'Saved',
            start: start,
            end: start.add(const Duration(hours: 1))),
      ],
    ));
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    expect(api.polls, 1);
    api.manifest.completeError(Exception('offline'));
    await tester.pump(const Duration(minutes: 2));
    expect(api.polls, 2);
    expect(player.registeredLiveStreamUrl, 'https://example.com/live');
    expect(find.byTooltip('Broadcast schedule'), findsOneWidget);
  });

  testWidgets('schedule failure retains slots and merges newly loaded days',
      (tester) async {
    final api = _ControlledApi();
    final start = DateTime.now().add(const Duration(hours: 1));
    await StorageService().saveCachedArchive(ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      schedule: [
        ScheduledShow(
            name: 'Saved',
            start: start,
            end: start.add(const Duration(hours: 1))),
      ],
    ));
    api.manifest.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      scheduleUrl: 'https://example.com/schedule',
      archiveDayUrls: const {'Friday': 'https://example.com/friday'},
    ));
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pump();
    await tester.pump();
    api.days['Friday']!.single
        .complete(_archiveResponse({'Friday': 'Loaded'}).archive['Friday']!);
    await tester.pumpAndSettle();
    api.schedule.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    final cached = (await StorageService().getCachedArchive())!;
    expect(cached.schedule.single.name, 'Saved');
    expect(cached.archive.keys, ['Friday']);
  });

  testWidgets('dismissing Schedule during its entrance skips the archive load',
      (tester) async {
    final api = _ControlledApi();
    final start = DateTime.now().add(const Duration(hours: 1));
    api.manifest.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      archiveDayUrls: const {'Friday': 'https://example.com/friday'},
      schedule: [
        ScheduledShow(
            name: 'Radio show',
            start: start,
            end: start.add(const Duration(hours: 1))),
      ],
    ));
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Broadcast schedule'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Broadcast schedule'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Broadcast schedule'), findsNothing);
    expect(api.days, isEmpty);
  });

  testWidgets('cold schedule resolves followed shows as archive days arrive',
      (tester) async {
    const name = 'Miles Ahead Radio - Will Miles';
    await StorageService().followShow(name);
    final api = _ControlledApi();
    final start = DateTime.now().add(const Duration(days: 1));
    api.manifest.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      archiveDayUrls: const {
        'Friday': 'https://example.com/friday',
        'Saturday': 'https://example.com/saturday',
        'Sunday': 'https://example.com/sunday',
      },
      schedule: [
        for (final title in ['Miles Ahead Radio', 'Unmatched'])
          ScheduledShow(
              name: title,
              start: start,
              end: start.add(const Duration(hours: 1))),
      ],
    ));
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    expect(api.days, isEmpty);
    await tester.tap(find.byTooltip('Broadcast schedule'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Miles Ahead Radio'), findsWidgets);
    expect(api.days, isEmpty);
    await tester.pumpAndSettle();
    expect(api.days.keys, unorderedEquals(['Friday', 'Saturday', 'Sunday']));
    expect(find.text('FOLLOWING'), findsNothing);
    final unmatched = tester.widget<Text>(find.text('Unmatched'));
    final header = tester.widget<Text>(find.text('Broadcast schedule'));
    api.days['Sunday']!.single.completeError(Exception('offline'));
    api.days['Friday']!.single
        .complete(_archiveResponse({'Friday': name}).archive['Friday']!);
    await tester.pumpAndSettle();
    expect(find.text('FOLLOWING'), findsOneWidget);
    expect(tester.widget(find.text('Unmatched')), same(unmatched));
    expect(tester.widget(find.text('Broadcast schedule')), same(header));
    expect(find.byTooltip('Open show archive'), findsOneWidget);
    await tester.tap(find.byTooltip('Open show archive'));
    await tester.pumpAndSettle();
    api.days['Saturday']!.single
        .complete(_archiveResponse({'Saturday': name}).archive['Saturday']!);
    await tester.pumpAndSettle();
    final detail =
        tester.widget<ShowDetailScreen>(find.byType(ShowDetailScreen));
    expect(detail.show.episodes, hasLength(2));
  });

  testWidgets(
      'one-tap play keeps Archive open and passes the ordered show to the queue',
      (tester) async {
    const name = 'Night shift';
    final older = _archiveEpisode('[2026.11.01] Older', name, 'old');
    final newer = _archiveEpisode('[2026.11.08] Newer', name, 'new');
    final other = _archiveEpisode('[2026.11.04] Guest', 'Day shift', 'guest');
    final api = _PendingApiService();
    api._completer
        .complete(ApiResponse(live: 'https://example.com/live', archive: {
      'Monday': ArchiveDay(day: 'Monday', shows: [
        Show(name: name, episodes: [older, newer]),
        Show(name: 'No recordings', episodes: []),
      ]),
      'Tuesday': ArchiveDay(day: 'Tuesday', shows: [
        Show(name: name, episodes: [older]),
        Show(name: other.show, episodes: [other]),
      ]),
    }));
    final player = _FakeAudioPlayerService();
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play latest from No recordings'), findsNothing);
    await StorageService().markEpisodeCompleted(newer.id);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Latest played'), findsOneWidget);
    final play = find.byTooltip('Play latest from $name');
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(player.currentEpisode, same(newer));
    expect(player.lastShow, [newer, older]);
    expect(find.byType(ShowDetailScreen), findsNothing);
    expect(find.byType(MiniPlayer), findsOneWidget);
    final control = find.ancestor(of: play, matching: find.byType(IconButton));
    final button = tester.widget<IconButton>(control);
    player.emitPosition(const Duration(seconds: 1));
    await tester.pump();
    expect(tester.widget(control), same(button));
    await tester.tap(play);
    await tester.pumpAndSettle();
    expect(player.playPauseCalls, 1);
    expect(player.episodeStarts, 1);

    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widgetList<ShowListItem>(find.byType(ShowListItem))
            .map((row) => row.recording),
        [newer, other, older]);
    await tester.tap(find.byTooltip('Play Older 1 November 2026'));
    await tester.pumpAndSettle();
    expect(player.currentEpisode, same(older));
    expect(player.episodeStarts, 2);
    await tester.tap(find.text(name).first);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<ShowDetailScreen>(find.byType(ShowDetailScreen))
            .show
            .episodes,
        [newer, older]);
    for (final episode in [newer, older]) {
      final row = find.widgetWithText(EpisodeListItem, episode.title);
      final cover =
          find.descendant(of: row, matching: find.byType(PlayerHeroCover));
      expect(tester.widget<PlayerHeroCover>(cover).name, name);
      expect(
          find.descendant(
              of: row, matching: find.text('Aired ${episode.dateLabel}')),
          findsOneWidget);
      expect(find.descendant(of: row, matching: find.byType(PlayedWordmark)),
          episode == newer ? findsOneWidget : findsNothing);
    }
    expect(find.text("NOV '26"), findsNothing);
    expect(find.byTooltip('Add to favourites'), findsNWidgets(2));
    expect(player.episodeStarts, 2);
  });

  testWidgets(
      'Latest loads remaining days on demand and keeps playable results during retry',
      (tester) async {
    final api = _V2ProgressiveApiService(
      updated: DateTime.utc(2026, 12, 3),
      days: _archiveResponse({'Monday': 'Early', 'Friday': 'Late'}).archive,
      failingDaysOnce: {'Friday'},
    );
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday']);
    await tester.tap(find.text('Latest'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, ['Monday', 'Friday']);
    expect(find.byTooltip('Play Early mix'), findsOneWidget);
    await tester.tap(find.text('Retry missing days'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play Late mix'), findsOneWidget);
    expect(api.dayFetchCalls, ['Monday', 'Friday', 'Friday']);
  });

  testWidgets('Radio shows one wordmark as the sidebar appears and disappears',
      (tester) async {
    PlatformUtils.debugIsDesktopOverride = true;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(720, 800);
    addTearDown(tester.view.reset);
    final data = _archiveResponse({'Monday': 'Night shift'});
    await tester.pumpWidget(_archiveTestApp(_RefreshApiService(data, data)));
    await tester.pumpAndSettle();

    final logo = find.byType(ShortwaveWordmark);
    final playerLogo =
        find.descendant(of: find.byType(FullPlayer), matching: logo);
    expect(logo, findsOneWidget);
    expect(playerLogo, findsNothing);

    tester.view.physicalSize = const Size(719, 800);
    await tester.pumpAndSettle();
    expect(logo, findsOneWidget);
    expect(playerLogo, findsOneWidget);
  });

  testWidgets(
      'wide Archive shows a single full player and collapses back to the mini player',
      (tester) async {
    PlatformUtils.debugIsDesktopOverride = true;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);
    final data = _archiveResponse({'Monday': 'Night shift'});
    final player = _FakeAudioPlayerService();
    await tester.pumpWidget(
        _archiveTestApp(_RefreshApiService(data, data), player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Play latest from Night shift'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer, skipOffstage: false), findsOneWidget);
    expect(find.byType(MiniPlayer), findsNothing);
    expect(find.text('NIGHT SHIFT MIX'), findsOneWidget);
    tester.view.physicalSize = const Size(900, 720);
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsNothing);
    expect(find.byType(MiniPlayer), findsOneWidget);
    for (final width in [720.0, 719.0, 400.0, 1099.0, 1100.0]) {
      tester.view.physicalSize = Size(width, 560);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
          find.byType(width >= 1100 ? FullPlayer : MiniPlayer), findsOneWidget);
    }
    expect(player.episodeStarts, 1);
  });

  testWidgets('Play latest starts the newest valid date from a saved show',
      (tester) async {
    const name = 'Xposure';
    final newest = _archiveEpisode('20261209-220110-New', name, 'new');
    final player = _FakeAudioPlayerService();
    final archive = ApiResponse(live: 'https://example.com/live', archive: {
      'Friday': ArchiveDay(day: 'Friday', shows: [
        Show(name: name, episodes: [
          _archiveEpisode('[2026.13.02] Invalid', name, 'invalid'),
          _archiveEpisode('Undated', name, 'undated'),
          _archiveEpisode('[2026.11.24] Old', name, 'old'),
          newest,
        ]),
      ]),
    });
    await tester.pumpWidget(
        _archiveTestApp(_RefreshApiService(archive, archive), player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play latest'));
    await tester.pumpAndSettle();
    expect(player.currentEpisode?.id, newest.id);
  });

  testWidgets('Stale cache with unchanged v2 updated preserves cached days', (
    tester,
  ) async {
    final storage = StorageService();
    final updated = DateTime.utc(2026, 12, 3, 5);
    final cached = ApiResponse(
      live: 'https://example.com/live',
      updated: updated,
      archiveDayUrls: const {
        'Monday': 'https://bd.maido.io/v2/archive/monday.json',
      },
      archive: {
        'Monday': ArchiveDay(
          day: 'Monday',
          shows: [Show(name: 'Preserved Show', episodes: [])],
        ),
      },
    );
    await storage.saveCachedArchive(
      cached,
      fetchedAt: DateTime.utc(2026, 12, 3, 5, 0),
    );

    final api = _V2ProgressiveApiService(
      updated: updated,
      days: {
        'Monday': ArchiveDay(
          day: 'Monday',
          shows: [Show(name: 'Should Not Refetch', episodes: [])],
        ),
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: api,
          playerService: _FakeAudioPlayerService(),
          storageService: storage,
          now: () => DateTime.utc(2026, 12, 3, 6, 30),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(api.manifestCalls, 1);
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(api.dayFetchCalls, isEmpty);
    expect(find.text('Preserved Show'), findsOneWidget);
  });

  testWidgets('Archive pull-to-refresh handles empty days and failed fetches', (
    tester,
  ) async {
    final initial = _archiveResponse({'Friday': null});
    final refreshed = _archiveResponse({
      'Monday': 'New Monday',
      'Friday': 'New Friday',
    });
    final api = _RefreshApiService(initial, refreshed);
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('No shows on Friday'), findsOneWidget);
    expect(api.fetchCallCount, 1);

    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(api.fetchCallCount, 2);
    expect(api.nowPlayingCallCount, 2);
    expect(find.text('New Friday'), findsOneWidget);
    expect(
      (await StorageService().getCachedArchive())?.toJson(),
      refreshed.toJson(),
    );

    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(api.fetchCallCount, 3);
    expect(find.text('New Friday'), findsOneWidget);
    expect(
      find.text('Could not refresh archive. Showing saved copy.'),
      findsOneWidget,
    );
    expect(
      (await StorageService().getCachedArchive())?.toJson(),
      refreshed.toJson(),
    );
  });

  testWidgets(
      'selecting an episode in the archive opens its player and reopens it without restarting',
      (tester) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    final mix = Episode(
        name: 'Midnight mix',
        show: 'Night shift',
        url: 'https://example.com/mix',
        encodedUrl: 'https://example.com/mix');
    api._completer
        .complete(ApiResponse(live: 'https://example.com/live', archive: {
      'Monday': ArchiveDay(day: 'Monday', shows: [
        Show(name: mix.show, episodes: [mix])
      ])
    }));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
            apiService: api,
            playerService: player,
            storageService: StorageService())));
    await tester.pumpAndSettle();

    for (var selection = 0; selection < 2; selection++) {
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mix.show));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mix.name));
      await tester.pumpAndSettle();
      expect(find.byType(FullPlayer), findsOneWidget);
      expect(find.text(mix.name.toUpperCase()), findsOneWidget);
      expect(player.episodeStarts, 1);
    }
  });

  testWidgets('following from show pages and rows builds the latest feed',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final older = _archiveEpisode('[2026.11.20] Older set', 'Night shift', '1');
    final newest =
        _archiveEpisode('[2026.12.02] Newest set', 'Night shift', '2');
    final middle =
        _archiveEpisode('[2026.11.25] Another set', 'Day shift', '3');
    final undated = _archiveEpisode('Undated set', 'Day shift', '4');
    final api = _PendingApiService();
    api._completer.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: {
        'Monday': ArchiveDay(day: 'Monday', shows: [
          Show(name: older.show, episodes: [older, newest]),
        ]),
        'Friday': ArchiveDay(day: 'Friday', shows: [
          Show(name: middle.show, episodes: [undated, middle]),
        ]),
      },
    ));
    await tester.pumpWidget(_archiveTestApp(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(find.text('No followed shows yet'), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);

    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(older.show));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unfollow show'), findsOneWidget);

    await tester.tap(find.text('Fri'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Follow show'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unfollow show'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Following'));
    await tester.pumpAndSettle();
    expect(find.text('LATEST FROM YOUR SHOWS'), findsOneWidget);
    expect(
      tester
          .widgetList<EpisodeListItem>(find.byType(EpisodeListItem))
          .map((row) => row.episode.id),
      [newest.id, middle.id, older.id, undated.id],
    );

    await StorageService().saveProgress(_progressFor(middle, DateTime.now()));
    await tester.pumpAndSettle();
    final cover = find.byKey(ValueKey('filter-${older.show}'));
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(find.text('All shows'), findsOneWidget);
    expect(find.text('CONTINUE LISTENING'), findsOneWidget);
    expect(find.text(middle.title), findsOneWidget);
    expect(
        tester
            .widgetList<EpisodeListItem>(find.byType(EpisodeListItem))
            .map((row) => row.episode.id),
        [newest.id, older.id]);
    expect(find.text('Wed, 2 Dec 2026'), findsOneWidget);
    await StorageService().clearProgress(middle.id);
    await tester.pumpAndSettle();
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(find.text(middle.title), findsOneWidget);
    await tester.tap(cover);
    await tester.pumpAndSettle();
    await tester.tap(find.text('All shows'));
    await tester.pumpAndSettle();
    expect(find.text(middle.title), findsOneWidget);
    await tester.tap(cover);
    await tester.pumpAndSettle();
    await tester.longPress(cover);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(cover, findsNothing);
    expect(find.text(newest.title), findsNothing);
    expect(find.text(middle.title), findsOneWidget);
  });

  testWidgets('archive search groups matching shows and plays guest results',
      (tester) async {
    final player = _FakeAudioPlayerService();
    final older =
        _archiveEpisode('[2026.11.20] Guest B2B set', 'Day shift', '1');
    final newest =
        _archiveEpisode('Guest [2026.12.02]B2B session', 'Night shift', '2');
    final api = _PendingApiService();
    api._completer.complete(ApiResponse(
      live: 'https://example.com/live',
      archive: {
        'Monday': ArchiveDay(day: 'Monday', shows: [
          Show(name: 'Guest B2B Radio', episodes: []),
          Show(name: older.show, episodes: [older]),
        ]),
        'Friday': ArchiveDay(day: 'Friday', shows: [
          Show(name: newest.show, episodes: [newest]),
        ]),
      },
    ));
    await tester.pumpWidget(_archiveTestApp(api, player: player));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search shows and episodes'));
    await tester.pumpAndSettle();
    final search = find.byType(TextField);
    await tester.enterText(search, 'no match');
    await tester.pumpAndSettle();
    expect(find.text('No shows or episodes match "no match"'), findsOneWidget);

    await tester.enterText(search, 'gUeSt B2b');
    await tester.pumpAndSettle();
    expect(find.text('SHOWS'), findsOneWidget);
    expect(find.text('EPISODES'), findsOneWidget);
    final showRow = tester.widget<ShowListItem>(find.byType(ShowListItem));
    expect(showRow.show.name, 'Guest B2B Radio');
    expect(showRow.dayLabel, 'Monday');
    expect(
      tester
          .widgetList<EpisodeListItem>(find.byType(EpisodeListItem))
          .map((row) => row.episode.id),
      [newest.id, older.id],
    );

    await tester.tap(find.text(newest.title));
    await tester.pumpAndSettle();
    expect(player.currentEpisode, same(newest));
    expect(player.episodeStarts, 1);
    expect(find.byType(FullPlayer), findsOneWidget);
  });

  testWidgets('Desktop adaptive navigation highlights the Radio destination', (
    tester,
  ) async {
    PlatformUtils.debugIsDesktopOverride = true;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    int? selectedIndex;

    const destinations = [
      NavigationItem(
        icon: Icons.radio_outlined,
        selectedIcon: Icons.radio,
        label: 'Radio',
        index: 0,
        isProminent: true,
      ),
      NavigationItem(
        icon: Icons.library_music_outlined,
        selectedIcon: Icons.library_music,
        label: 'Archive',
        index: 1,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AdaptiveNavigation(
          currentIndex: 0,
          onDestinationSelected: (index) => selectedIndex = index,
          destinations: destinations,
          content: const SizedBox.shrink(),
        ),
      ),
    );

    final Icon activeRadioIcon = tester.widget(find.byIcon(Icons.radio));
    expect(activeRadioIcon.color, isNotNull);

    await tester.tap(find.text('Archive'));
    await tester.pump();
    expect(selectedIndex, 1);
  });

  testWidgets('MiniPlayer dock appears on browse tabs while audio is active', (
    tester,
  ) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    final mix = Episode(
      name: '[2026.11.16] Midnight mix',
      show: 'Night shift',
      url: 'https://example.com/mix',
      encodedUrl: 'https://example.com/mix',
    );
    api._completer.complete(
      ApiResponse(
        live: 'https://example.com/live',
        archive: {
          'Monday': ArchiveDay(
            day: 'Monday',
            shows: [
              Show(name: mix.show, episodes: [mix]),
            ],
          ),
        },
      ),
    );

    await player.playEpisode(mix);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: api,
          playerService: player,
          storageService: StorageService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FullPlayer), findsOneWidget);
    expect(find.byType(MiniPlayer), findsNothing);

    for (final label in [
      'Archive',
      'Favourites',
      if (DownloadService.isSupported) 'Downloads',
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
    }

    await tester.tap(find.byType(MiniPlayer));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsOneWidget);
    expect(find.byType(MiniPlayer), findsNothing);
  });

  testWidgets('HomeScreen aligns supported mobile destinations evenly', (
    tester,
  ) async {
    PlatformUtils.debugIsDesktopOverride = false;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final api = _PendingApiService();
    api._completer.complete(
      ApiResponse(live: 'https://example.com/live', archive: {}),
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: HomeScreen(
        apiService: api,
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
      ),
    ));
    await tester.pumpAndSettle();

    final navigation =
        tester.widget<AdaptiveNavigation>(find.byType(AdaptiveNavigation));
    final labels = [
      'Radio',
      'Archive',
      'Favourites',
      if (DownloadService.isSupported) 'Downloads',
    ];
    expect(navigation.destinations.map((item) => item.label), labels);
    expect(
      navigation.destinations.map((item) => item.index),
      List.generate(labels.length, (index) => index),
    );
    expect(
        navigation.destinations.singleWhere((item) => item.isProminent).label,
        'Radio');

    final centers =
        labels.map((label) => tester.getCenter(find.text(label))).toList();
    final spacing = centers[1].dx - centers[0].dx;
    for (var index = 1; index < centers.length; index++) {
      expect(centers[index].dy, closeTo(centers[0].dy, 0.5));
      expect(centers[index].dx - centers[index - 1].dx, closeTo(spacing, 1.5));
    }
  });

  testWidgets(
      'HomeScreen preserves tab state across switches and ignores position-only ticks',
      (tester) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    final storage = StorageService();
    final mix = Episode(
      name: '[2026.11.16] Midnight mix',
      show: 'Night shift',
      url: 'https://example.com/mix',
      encodedUrl: 'https://example.com/mix',
    );
    api._completer.complete(
      ApiResponse(
        live: 'https://example.com/live',
        archive: {
          'Monday': ArchiveDay(
            day: 'Monday',
            shows: [
              Show(name: mix.show, episodes: [mix]),
            ],
          ),
        },
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: api,
          playerService: player,
          storageService: storage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Archive, enter a search query, switch to Radio, and return to Archive.
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search shows and episodes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Night');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ShowListItem, 'Night shift'), findsOneWidget);

    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsOneWidget);

    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    // Search query is preserved because the tab stayed mounted in IndexedStack.
    expect(find.text('Night'), findsOneWidget);

    // Open Favourites while empty, then favourite an episode via StorageService:
    // FavouritesScreen should update reactively without needing to recreate the tab.
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('No favourites yet'), findsOneWidget);

    await storage.addToFavourites(mix.id);
    await tester.pumpAndSettle();
    expect(find.text('Midnight mix'), findsOneWidget);

    // Emit position ticks and verify the widget tree stays healthy without errors.
    player.emitPosition(const Duration(seconds: 5));
    player.emitPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'title bar inset moves controls and preserves state in full screen',
      (tester) async {
    final inset = ValueNotifier(EdgeInsets.zero);
    addTearDown(inset.dispose);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => AppSafeAreaMediaQuery(
        insetsOverride: inset,
        child: child!,
      ),
      home: const Scaffold(body: SafeArea(child: TextField())),
    ));
    final field = find.byType(TextField);
    final state = tester.state(field);
    for (final height in [32.0, 0.0]) {
      inset.value = EdgeInsets.only(top: height);
      await tester.pump();
      expect(tester.getTopLeft(field).dy, height);
      expect(tester.state(field), same(state));
    }
  });

  test('mergeAppSafeArea avoids double padding and respects keyboard insets',
      () {
    const base = MediaQueryData(
      size: Size(393, 852),
      viewPadding: EdgeInsets.only(top: 20),
      padding: EdgeInsets.only(top: 20),
    );
    final merged = mergeAppSafeArea(
      base,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(merged.viewPadding, const EdgeInsets.only(top: 59, bottom: 34));
    expect(merged.padding, const EdgeInsets.only(top: 59, bottom: 34));

    // When a native/future Flutter web view already provides the same insets,
    // merging must not double-pad.
    final alreadyPadded = mergeAppSafeArea(
      merged,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(
      alreadyPadded.viewPadding,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(alreadyPadded.padding, const EdgeInsets.only(top: 59, bottom: 34));

    // When the soft keyboard is visible, bottom padding collapses to zero
    // while viewPadding preserves the hardware inset.
    final withKeyboard = mergeAppSafeArea(
      base.copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(
      withKeyboard.viewPadding,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(withKeyboard.padding, const EdgeInsets.only(top: 59, bottom: 0));
  });

  testWidgets(
      'AppSafeAreaMediaQuery lifts mobile bottom nav above iOS home indicator',
      (tester) async {
    PlatformUtils.debugIsDesktopOverride = false;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final insets = ValueNotifier<EdgeInsets>(
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    addTearDown(insets.dispose);

    const destinations = [
      NavigationItem(
        icon: Icons.radio_outlined,
        selectedIcon: Icons.radio,
        label: 'Radio',
        index: 0,
        isProminent: true,
      ),
      NavigationItem(
        icon: Icons.library_music_outlined,
        selectedIcon: Icons.library_music,
        label: 'Archive',
        index: 1,
      ),
      NavigationItem(
        icon: Icons.favorite_outline,
        selectedIcon: Icons.favorite,
        label: 'Favourites',
        index: 2,
      ),
      NavigationItem(
        icon: Icons.download_outlined,
        selectedIcon: Icons.download,
        label: 'Downloads',
        index: 3,
      ),
    ];

    int? selectedIndex;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => AppSafeAreaMediaQuery(
          insetsOverride: insets,
          child: child ?? const SizedBox.shrink(),
        ),
        home: AdaptiveNavigation(
          currentIndex: 0,
          onDestinationSelected: (index) => selectedIndex = index,
          destinations: destinations,
          content: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Every nav item's label must sit completely clear of the 34px Home Indicator zone.
    const homeIndicatorTop = 852.0 - 34.0;
    for (final label in ['Radio', 'Archive', 'Favourites', 'Downloads']) {
      final rect = tester.getRect(find.text(label));
      expect(
        rect.bottom,
        lessThan(homeIndicatorTop),
        reason: '$label overlaps the iPhone Home Indicator zone',
      );
    }

    await tester.tap(find.text('Archive'));
    await tester.pump();
    expect(selectedIndex, 1);

    await tester.tap(find.text('Favourites'));
    await tester.pump();
    expect(selectedIndex, 2);

    await tester.tap(find.text('Downloads'));
    await tester.pump();
    expect(selectedIndex, 3);
  });
}

Widget _archiveTestApp(ApiService api,
        {AudioPlayerService? player, DateTime? now}) =>
    MaterialApp(
      theme: AppTheme.darkTheme,
      home: HomeScreen(
        apiService: api,
        playerService: player ?? _FakeAudioPlayerService(),
        now: () => now ?? DateTime.utc(2026, 12, 3),
        storageService: StorageService(),
      ),
    );

Episode _archiveEpisode(String name, String show, String path) {
  final url = 'https://example.com/$path.mp3';
  return Episode(name: name, show: show, url: url, encodedUrl: url);
}

ListeningProgress _progressFor(Episode episode, DateTime lastPlayed) =>
    ListeningProgress(
      episodeId: episode.id,
      episodeName: episode.name,
      showName: episode.show,
      position: const Duration(minutes: 12),
      duration: const Duration(minutes: 58),
      lastPlayed: lastPlayed,
    );

class _IdleAudioBackend extends Fake implements audio.AudioPlayer {
  @override
  Stream<audio.PlayerEvent> get playerEventStream => const Stream.empty();
  @override
  Stream<audio.IcyMetadata?> get icyMetadataStream => const Stream.empty();
  @override
  Stream<audio.PlayerState> get playerStateStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<audio.PlayerException> get errorStream => const Stream.empty();
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> dispose() async {}
}

ApiResponse _archiveResponse(
  Map<String, String?> showsByDay, {
  String live = 'https://example.com/live',
}) =>
    ApiResponse(
      live: live,
      updated: DateTime.utc(2026, 3, 19),
      archive: {
        for (final MapEntry(key: day, value: showName) in showsByDay.entries)
          day: ArchiveDay(
            day: day,
            shows: [
              if (showName != null)
                Show(
                  name: showName,
                  episodes: [
                    Episode(
                      name: '$showName mix',
                      show: showName,
                      url: 'https://example.com/$day.mp3',
                      encodedUrl: 'https://example.com/$day.mp3',
                    ),
                  ],
                ),
            ],
          ),
      },
    );

class _ControlledApi extends ApiService {
  final manifest = Completer<ApiResponse>();
  var schedule = Completer<List<ScheduledShow>>();
  final days = <String, List<Completer<ArchiveDay>>>{};
  int polls = 0;
  bool deferPolls = false;
  final pendingPolls = <Completer<String?>>[];
  int scheduleCalls = 0;

  @override
  Future<ApiResponse> fetchArchive() => manifest.future;

  @override
  Future<List<ScheduledShow>> fetchSchedule(String url) {
    scheduleCalls++;
    return schedule.future;
  }

  @override
  Future<ArchiveDay> fetchArchiveDay(String day, String url) {
    final pending = Completer<ArchiveDay>();
    (days[day] ??= []).add(pending);
    return pending.future;
  }

  @override
  Future<String?> fetchNowPlaying() async {
    polls++;
    if (!deferPolls) return null;
    final pending = Completer<String?>();
    pendingPolls.add(pending);
    return pending.future;
  }
}

class _RefreshApiService extends ApiService {
  _RefreshApiService(this.initial, this.refreshed);

  final ApiResponse initial;
  final ApiResponse refreshed;
  int fetchCallCount = 0;
  int nowPlayingCallCount = 0;

  @override
  Future<ApiResponse> fetchArchive() async {
    switch (++fetchCallCount) {
      case 1:
        return initial;
      case 2:
        return refreshed;
      default:
        throw Exception('backend unreachable');
    }
  }

  @override
  Future<String?> fetchNowPlaying() async {
    nowPlayingCallCount++;
    return null;
  }
}

class _PendingApiService extends ApiService {
  final Completer<ApiResponse> _completer = Completer<ApiResponse>();
  String? nowPlaying;

  @override
  Future<ApiResponse> fetchArchive() => _completer.future;

  @override
  Future<String?> fetchNowPlaying() async => nowPlaying;
}

class _FailingApiService extends ApiService {
  @override
  Future<String?> fetchNowPlaying() async => null;

  int fetchCallCount = 0;

  @override
  Future<ApiResponse> fetchArchive() {
    fetchCallCount += 1;
    throw Exception('backend unreachable');
  }
}

class _V2ProgressiveApiService extends ApiService {
  _V2ProgressiveApiService({
    required this.updated,
    required this.days,
    Set<String> failingDaysOnce = const {},
  }) : _failingDaysOnce = Set.of(failingDaysOnce);

  final DateTime updated;
  final Map<String, ArchiveDay> days;
  final Set<String> _failingDaysOnce;
  int manifestCalls = 0;
  final List<String> dayFetchCalls = [];

  @override
  Future<String?> fetchNowPlaying() async => null;

  @override
  Future<ApiResponse> fetchArchive() async {
    manifestCalls++;
    return ApiResponse(
      live: 'https://example.com/live',
      archive: const {},
      archiveDayUrls: {
        for (final day in days.keys)
          day: 'https://bd.maido.io/v2/archive/${day.toLowerCase()}.json',
      },
      updated: updated,
    );
  }

  @override
  Future<ArchiveDay> fetchArchiveDay(String day, String url) async {
    dayFetchCalls.add(day);
    if (_failingDaysOnce.remove(day)) {
      throw Exception('temporary failure for $day');
    }
    return days[day]!;
  }
}

class _FakeAudioPlayerService extends ChangeNotifier with FakePlayerQueue {
  String? _icyTitle;
  String? _fallbackTitle;
  final liveStarts = <String>[];
  final skips = <Duration>[];
  int playPauseCalls = 0;
  PlayerState playbackState = PlayerState.idle;

  @override
  String? get liveNowPlaying => (isLive ? _icyTitle : null) ?? _fallbackTitle;

  @override
  void updateLiveMetadata(String? title) {
    _fallbackTitle = title;
    notifyListeners();
  }

  void emitIcyTitle(String? title) {
    _icyTitle = title;
    notifyListeners();
  }

  @override
  PlayerState get state =>
      isReconnecting ? PlayerState.buffering : playbackState;

  @override
  bool get isEpisodeRestored => false;

  @override
  bool get hasSleepTimer => false;

  @override
  Duration? get sleepTimerRemaining => null;

  @override
  bool get sleepTimerEndOfEpisode => false;

  @override
  Episode? currentEpisode;

  int episodeStarts = 0;
  List<Episode>? lastShow;

  @override
  bool isLive = false;

  @override
  bool isReconnecting = false;

  void emitReconnecting(bool value) {
    isReconnecting = value;
    notifyListeners();
  }

  Duration _position = Duration.zero;

  @override
  Duration get position => _position;

  void emitPosition(Duration next) {
    _position = next;
    notifyListeners();
  }

  @override
  Duration duration = Duration.zero;

  @override
  String? get error => null;

  @override
  bool get hasError => false;

  @override
  bool get isPlaying => playbackState == PlayerState.playing;

  @override
  bool get isLoading => isReconnecting;

  @override
  Future<void> pause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> playEpisode(
    Episode episode, {
    Duration? startPosition,
    List<Episode>? showEpisodes,
  }) async {
    isLive = false;
    currentEpisode = episode;
    lastShow = showEpisodes;
    episodeStarts++;
    notifyListeners();
  }

  @override
  Future<void> playLiveStream(String url) async {
    liveStarts.add(url);
    isLive = true;
    currentEpisode = null;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> skipBackward(Duration duration) async => skips.add(-duration);

  @override
  Future<void> skipForward(Duration duration) async => skips.add(duration);

  @override
  Future<void> stop() async {}

  @override
  Future<void> togglePlayPause() async {
    playPauseCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
