import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/models/show_index.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:bassdrive_radio/services/download_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/services/sync/sync_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late _AudioBackend backend;
  late _Downloads downloads;
  late AudioPlayerService service;
  const firstRetry = Duration(milliseconds: 5);
  const secondRetry = Duration(milliseconds: 10);
  final episode = Episode(
      name: 'Mix',
      show: 'Show',
      url: 'https://example.com/mix.mp3',
      encodedUrl: 'https://example.com/mix.mp3');

  Future<void> saveProgress(Duration position, {bool isCompleted = false}) {
    return StorageService().saveProgress(ListeningProgress(
      episodeId: episode.id,
      episodeName: episode.name,
      showName: episode.show,
      position: position,
      lastPlayed: DateTime.now(),
      isCompleted: isCompleted,
    ));
  }

  void createPlayer() {
    backend = _AudioBackend();
    downloads = _Downloads();
    service = AudioPlayerService(
      player: backend,
      downloads: downloads,
      // Only widget test bodies have a fake clock, unlike setUp and unit tests.
      now: () => binding.inTest ? binding.clock.now() : DateTime.now(),
      liveReconnectDelays: const [firstRetry, secondRetry],
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().initialize();
    createPlayer();
  });
  tearDown(() => service.dispose());

  test('live clock ticks stay quiet while metadata and archive progress update',
      () async {
    await service.playLiveStream('https://example.com/live');
    var changes = 0;
    service.addListener(() => changes++);

    for (var i = 1; i <= 60; i++) {
      backend.positions.add(Duration(milliseconds: i * 16));
    }
    expect(service.position, const Duration(milliseconds: 960));
    expect(changes, 0);

    backend.emitIcy('Live show');
    expect(changes, 1);
    downloads.local.complete(null);
    await service.playEpisode(episode);
    changes = 0;
    backend.positions.add(const Duration(seconds: 4));
    expect(service.position, const Duration(seconds: 4));
    expect(changes, 1);
  });

  test(
      'car browser selects live and resumes an offline favourite on the same player',
      () async {
    final handler = service.mediaHandler;
    expect(
        (await handler.getChildren(AudioService.browsableRootId))
            .map((item) => item.id),
        ['live_stream', 'resume', 'favourites', 'downloads']);
    expect(await handler.getChildren('downloads'), isEmpty);
    service.carLibrary.prepare = (allDays) async {
      service.setLiveStreamUrl('https://example.com/live');
      if (allDays) {
        service.showIndex = ShowIndex({
          'Monday': ArchiveDay(day: 'Monday', shows: [
            Show(name: episode.show, episodes: [episode])
          ])
        });
      }
    };
    await handler.playFromMediaId('live_stream');
    expect(service.isLive, isTrue);
    await StorageService().addToFavourites(episode.id);
    await saveProgress(const Duration(minutes: 12));
    expect((await handler.getChildren('favourites')).single.id, episode.id);
    expect((await handler.getChildren('resume')).single.id, episode.id);
    downloads.local.complete('/offline/mix.mp3');
    await handler.playFromMediaId(episode.id);
    expect(backend.loaded, Uri.file('/offline/mix.mp3'));
    expect(backend.position, const Duration(minutes: 12));
    expect(handler.mediaItem.value?.id, episode.id);
    await handler.pause();
    expect(backend.playing, isFalse);
  });

  test('loads saved volume at startup and when switching sources', () async {
    await StorageService().setPlaybackVolume(0.4);
    service.dispose();
    createPlayer();
    expect(service.volume, 0.4);
    expect(backend.volume, 0.4);
    expect(service.isMuted, isFalse);

    await service.toggleMute();
    await service.playLiveStream('https://example.com/live');
    expect(backend.volume, 0.0);
    await service.toggleMute();
    downloads.local.complete(null);
    await service.playEpisode(episode);
    expect(backend.volume, 0.4);
  });

  test('volume changes clamp and persist while mute remains temporary',
      () async {
    final storage = StorageService();
    var notifications = 0;
    service.addListener(() => notifications++);

    await service.setVolume(-0.2);
    expect(service.effectiveVolume, 0.0);
    expect(storage.playbackVolume, 0.0);
    await service.setVolume(1.5);
    expect(service.effectiveVolume, 1.0);
    expect(backend.volume, 1.0);

    await service.adjustVolume(-0.1);
    expect(storage.playbackVolume, closeTo(0.9, 0.001));
    await service.toggleMute();
    expect(service.isMuted, isTrue);
    expect(service.effectiveVolume, 0.0);
    expect(backend.volume, 0.0);
    expect(storage.playbackVolume, closeTo(0.9, 0.001));
    await service.adjustVolume(-0.1);
    expect(service.isMuted, isTrue);
    expect(backend.volume, 0.0);
    expect(storage.playbackVolume, closeTo(0.8, 0.001));
    await service.adjustVolume(0.1);
    expect(service.isMuted, isFalse);
    expect(backend.volume, closeTo(0.9, 0.001));

    await service.toggleMute();
    await service.setVolume(0.3);
    expect(service.isMuted, isFalse);
    expect(backend.volume, 0.3);
    expect(storage.playbackVolume, 0.3);
    expect(notifications, 8);
  });

  group('Up Next and episode completion', () {
    final next = Episode(
      name: 'Next mix',
      show: 'Show',
      url: 'https://example.com/next.mp3',
      encodedUrl: 'https://example.com/next.mp3',
    );
    final queued = Episode(
      name: 'Queued mix',
      show: 'Other show',
      url: 'https://example.com/queued.mp3',
      encodedUrl: 'https://example.com/queued.mp3',
    );
    const liveUrl = 'https://example.com/live';
    final storage = StorageService();

    Future<void> completeEpisode({bool advances = false}) async {
      final nextPlaying = Completer<void>();
      void listener() {
        if (service.isPlaying && !nextPlaying.isCompleted) {
          nextPlaying.complete();
        }
      }

      if (advances) service.addListener(listener);
      try {
        backend.emitState(audio.ProcessingState.completed);
        if (advances) await nextPlaying.future;
      } finally {
        if (advances) service.removeListener(listener);
      }
    }

    setUp(() => downloads.local.complete(null));

    test('queue inserts, moves duplicates by ID, reorders, removes and clears',
        () {
      service.addToQueue(episode);
      service.addToQueue(next);
      final duplicate = Episode.fromJson(episode.toJson());
      service.addToQueue(duplicate);
      expect(service.queue, [next, duplicate]);

      service.playNext(duplicate);
      expect(service.queue, [duplicate, next]);
      service.playNext(queued);
      service.reorderQueue(0, 3);
      expect(service.queue, [duplicate, next, queued]);
      service.reorderQueue(2, 0);
      expect(service.queue, [queued, duplicate, next]);
      expect(() => service.queue.clear(), throwsUnsupportedError);

      service.removeFromQueueAt(1);
      expect(service.queue, [queued, next]);
      expect(service.hasQueue, isTrue);
      service.clearQueue();
      expect(service.queue, isEmpty);
      expect(service.hasQueue, isFalse);
    });

    test('playing a queued episode removes the selected item', () async {
      service.addToQueue(next);
      service.addToQueue(queued);

      await service.playQueuedAt(1);

      expect(service.currentEpisode, queued);
      expect(backend.loaded, Uri.parse(queued.encodedUrl));
      expect(service.queue, [next]);
    });

    test('completion advances through the queue before live handoff', () async {
      await storage.setEndOfEpisodeBehavior(EndOfEpisodeBehavior.handoffToLive);
      service.setLiveStreamUrl(liveUrl);
      service.addToQueue(queued);
      service.addToQueue(next);
      await service.playEpisode(episode);

      await completeEpisode(advances: true);
      expect(await storage.isEpisodeCompleted(episode.id), isTrue);
      expect(service.currentEpisode, queued);
      expect((await storage.getLastPlayedEpisode())?.id, queued.id);
      expect(service.queue, [next]);

      await completeEpisode(advances: true);
      expect(await storage.isEpisodeCompleted(queued.id), isTrue);
      expect(service.currentEpisode, next);
      expect(service.queue, isEmpty);
      expect(service.isLive, isFalse);

      await completeEpisode(advances: true);
      expect(service.isLive, isTrue);
      expect(backend.loaded, Uri.parse(liveUrl));
    });

    test('next in show uses days loaded after playback started', () async {
      await storage.setEndOfEpisodeBehavior(EndOfEpisodeBehavior.nextInShow);
      await service.playEpisode(episode, showEpisodes: [episode]);
      final older = Episode(
        name: 'Earlier',
        show: episode.show,
        url: 'https://example.com/earlier',
        encodedUrl: 'https://example.com/earlier',
      );
      service.showIndex = ShowIndex({
        'Friday': ArchiveDay(day: 'Friday', shows: [
          Show(name: episode.show, episodes: [older]),
        ]),
        'Saturday': ArchiveDay(day: 'Saturday', shows: [
          Show(name: episode.show, episodes: [episode, older]),
        ]),
      });
      await completeEpisode(advances: true);
      expect(service.currentEpisode, older);
    });

    test('completion follows the supplied show order and stops at the end',
        () async {
      await storage.setEndOfEpisodeBehavior(EndOfEpisodeBehavior.nextInShow);
      await service.playEpisode(episode, showEpisodes: [episode, next]);

      await completeEpisode(advances: true);
      expect(service.currentEpisode, next);
      expect(backend.loaded, Uri.parse(next.encodedUrl));

      await completeEpisode();
      expect(service.currentEpisode, isNull);
      expect(service.state, PlayerState.idle);
      expect(await storage.getLastPlayedEpisode(), isNull);
    });

    test('completion can hand off to live without prior live playback',
        () async {
      await storage.setEndOfEpisodeBehavior(EndOfEpisodeBehavior.handoffToLive);
      service.setLiveStreamUrl(liveUrl);
      await service.playEpisode(episode);

      await completeEpisode(advances: true);
      expect(service.currentEpisode, isNull);
      expect(service.isLive, isTrue);
      expect(backend.loaded, Uri.parse(liveUrl));
      expect(await storage.getLastPlayedEpisode(), isNull);
    });

    for (final (behavior, hasQueue) in [
      (EndOfEpisodeBehavior.nextInShow, true),
      (EndOfEpisodeBehavior.nextInShow, false),
      (EndOfEpisodeBehavior.handoffToLive, false),
    ]) {
      test('sleep timer blocks ${behavior.name} with queue=$hasQueue',
          () async {
        await storage.setEndOfEpisodeBehavior(behavior);
        service.setLiveStreamUrl(liveUrl);
        await service.playEpisode(episode, showEpisodes: [episode, next]);
        if (hasQueue) service.addToQueue(queued);
        service.setSleepTimerEndOfEpisode();

        await completeEpisode();

        expect(service.hasSleepTimer, isFalse);
        expect(service.state, PlayerState.idle);
        expect(service.currentEpisode, isNull);
        expect(service.isLive, isFalse);
        expect(backend.playing, isFalse);
        expect(backend.sourceLoads, 1);
        expect(service.queue, hasQueue ? [queued] : <Episode>[]);
        expect(await storage.isEpisodeCompleted(episode.id), isTrue);
        expect(await storage.getLastPlayedEpisode(), isNull);
      });
    }
  });

  group('live metadata', () {
    const streamUrl = 'https://example.com/live';

    test('seeds the live source and media session with the known title',
        () async {
      service.updateLiveMetadata('  Bassdrive Breakfast  ');
      await service.playLiveStream(streamUrl);

      final item =
          (backend.audioSource as audio.UriAudioSource).tag as MediaItem;
      expect(item.title, 'Bassdrive Breakfast');
      expect(item.artist, 'Bassdrive Live');
      expect(item.album, '24/7 Drum & Bass Radio');
      expect(service.mediaHandler.mediaItem.value, same(item));
    });

    test('publishes the first ICY title if it arrives during the load',
        () async {
      service.updateLiveMetadata('Scheduled show');
      backend.icyTitleOnLoad = 'Mix already on air';
      await service.playLiveStream(streamUrl);

      expect(service.liveNowPlaying, 'Mix already on air');
      expect(service.mediaHandler.mediaItem.value?.title, 'Mix already on air');
      expect(backend.sourceLoads, 1);
    });

    test('publishes ICY and polling fallback without reloading playback',
        () async {
      await service.playLiveStream(streamUrl);
      final session = service.mediaHandler;
      expect(session.mediaItem.value?.title, 'Bassdrive Live');
      expect(session.mediaItem.value?.artist, '24/7 Drum & Bass Radio');
      service.updateLiveMetadata('First show');
      expect(session.mediaItem.value?.title, 'First show');

      final titles = <String?>[];
      service.addListener(() => titles.add(service.liveNowPlaying));
      backend.emitIcy('  Live\t mix\n by DJ A  ');
      expect(service.liveNowPlaying, 'Live mix by DJ A');
      expect(session.mediaItem.value?.title, 'Live mix by DJ A');
      expect(session.queue.value.single.title, 'Live mix by DJ A');

      service.updateLiveMetadata('Next show');
      backend.emitIcy('Live mix by DJ A');
      expect(titles, ['Live mix by DJ A']);
      expect(session.mediaItem.value?.title, 'Live mix by DJ A');

      backend.emitIcy(' \n ');
      expect(service.liveNowPlaying, 'Next show');
      expect(session.mediaItem.value?.title, 'Next show');
      backend.emitIcy('DJ B');
      backend.emitIcy(null);
      expect(service.liveNowPlaying, 'Next show');
      expect(session.mediaItem.value?.title, 'Next show');

      service.updateLiveMetadata(null);
      expect(service.liveNowPlaying, isNull);
      expect(session.mediaItem.value?.title, 'Bassdrive Live');
      expect(session.mediaItem.value?.album, isNull);
      expect(backend.sourceLoads, 1);
      expect(backend.playing, isTrue);
      expect(session.playbackState.value.playing, isTrue);
      await session.pause();
      expect(session.playbackState.value.playing, isFalse);
      expect(session.mediaItem.value?.title, 'Bassdrive Live');
    });

    test('clears ICY on a new stream, archive playback, and stop', () async {
      service.updateLiveMetadata('Scheduled show');
      await service.playLiveStream(streamUrl);
      backend.emitIcy('First stream');
      await service.playLiveStream('https://example.com/alternate');
      expect(service.liveNowPlaying, 'Scheduled show');
      expect(service.mediaHandler.mediaItem.value?.title, 'Scheduled show');

      backend.emitIcy('Alternate stream');
      downloads.local.complete(null);
      await service.playEpisode(episode);
      backend.emitIcy('Ignored archive metadata');
      expect(service.liveNowPlaying, 'Scheduled show');
      expect(service.mediaHandler.mediaItem.value?.title, episode.displayName);

      await service.playLiveStream(streamUrl);
      backend.emitIcy('Back on air');
      await service.mediaHandler.stop();
      backend.emitIcy('Late metadata');
      expect(service.liveNowPlaying, 'Scheduled show');
      expect(service.mediaHandler.mediaItem.value, isNull);
      expect(service.isLive, isFalse);
    });
  });

  group('live reconnect', () {
    const url = 'https://example.com/live';
    const alternateUrl = 'https://example.com/alternate';

    void reconnectTest(
        String description, Future<void> Function(WidgetTester) body) {
      testWidgets(description, (tester) async {
        // Register listeners in the fake clock's zone so that backend
        // events schedule reconnect timers on that clock.
        service.dispose();
        createPlayer();
        // Keep optional artwork I/O out of the fake clock used for retries.
        binding.defaultBinaryMessenger
            .setMockMessageHandler('flutter/assets', (_) async => null);
        try {
          await service.playLiveStream(url);
          await body(tester);
        } finally {
          binding.defaultBinaryMessenger
              .setMockMessageHandler('flutter/assets', null);
          await service.stop();
        }
      });
    }

    test('pause releases the stream and both play controls reload it',
        () async {
      await service.playLiveStream(url);

      await service.pause();
      expect(backend.stopVolumes, [1.0]);
      expect(backend.pauseVolumes, isEmpty);
      expect(service.isLive, isTrue);
      expect(service.currentEpisode, isNull);
      expect(service.state, PlayerState.paused);
      expect(service.mediaHandler.playbackState.value.playing, isFalse);
      expect(service.mediaHandler.playbackState.value.processingState,
          AudioProcessingState.ready);

      // Stopping leaves the backend source available, so play must explicitly
      // load a new connection.
      expect(backend.audioSource, isNotNull);
      await service.play();
      expect(backend.loaded, Uri.parse(url));
      expect(backend.sourceLoads, 2);
      expect(service.state, PlayerState.playing);

      await service.pause();
      await service.togglePlayPause();
      expect(backend.loaded, Uri.parse(url));
      expect(backend.sourceLoads, 3);
      expect(service.state, PlayerState.playing);
    });

    test('a pending live pause cannot overwrite a newer archive selection',
        () async {
      await service.playLiveStream(url);
      downloads.local.complete(null);
      final stop = backend.pendingStop = Completer<void>();
      final pause = service.pause();

      await service.playEpisode(episode);
      stop.complete();
      await pause;

      expect(service.currentEpisode, same(episode));
      expect(service.isLive, isFalse);
      expect(service.state, PlayerState.playing);
      expect(service.mediaHandler.playbackState.value.playing, isTrue);
    });

    reconnectTest('a successful reconnect replenishes the retry budget',
        (tester) async {
      backend.loadFailures = 1;
      backend.emitError();
      backend.emitState(audio.ProcessingState.idle);
      expect(service.isReconnecting, isTrue);
      expect(service.state, PlayerState.buffering);
      expect(service.error, isNull);

      await tester.pump(firstRetry);
      expect(backend.sourceLoads, 2);
      expect(service.isReconnecting, isTrue);
      expect(service.state, PlayerState.buffering);
      await tester.pump(secondRetry);
      expect(backend.sourceLoads, 3);
      expect(service.state, PlayerState.playing);
      expect(service.isReconnecting, isFalse);

      backend.emitError();
      await tester.pump(firstRetry);
      expect(backend.sourceLoads, 4);
      expect(service.state, PlayerState.playing);
      expect(service.isReconnecting, isFalse);
    });

    for (final drop in [
      audio.ProcessingState.completed,
      audio.ProcessingState.idle,
    ]) {
      reconnectTest('an unexpected ${drop.name} reconnects live',
          (tester) async {
        backend.emitState(drop);
        expect(service.isLive, isTrue);
        expect(service.isReconnecting, isTrue);
        expect(service.state, PlayerState.buffering);

        await tester.pump(firstRetry);
        expect(backend.loaded, Uri.parse(url));
        expect(backend.sourceLoads, 2);
        expect(service.state, PlayerState.playing);
        expect(service.isReconnecting, isFalse);
      });
    }

    reconnectTest('load failures exhaust all retries and allow manual retry',
        (tester) async {
      backend.loadFailures = 3;
      await service.playLiveStream(alternateUrl);
      expect(service.isReconnecting, isTrue);

      await tester.pump(firstRetry);
      await tester.pump(secondRetry);
      expect(backend.sourceLoads, 4);
      expect(service.state, PlayerState.error);
      expect(service.error, contains('load failed'));
      expect(service.isLive, isTrue);
      expect(service.isReconnecting, isFalse);
      await tester.pump(secondRetry);
      expect(backend.sourceLoads, 4);

      await service.togglePlayPause();
      expect(backend.loaded, Uri.parse(alternateUrl));
      expect(backend.sourceLoads, 5);
      expect(service.state, PlayerState.playing);
    });

    reconnectTest('a failed live play request reconnects', (tester) async {
      await service.pause();
      backend.playFailures = 1;
      await service.play();
      await tester.pump();
      expect(service.isReconnecting, isTrue);

      await tester.pump(firstRetry);
      expect(backend.sourceLoads, 3);
      expect(service.state, PlayerState.playing);
      expect(service.isReconnecting, isFalse);
    });

    reconnectTest('repeated play request failures exhaust the retry budget',
        (tester) async {
      backend.playFailures = 2;
      backend.emitError();

      await tester.pump(firstRetry);
      expect(service.isReconnecting, isTrue);
      await tester.pump(secondRetry);
      expect(service.state, PlayerState.error);
      expect(service.error, contains('play failed'));
      expect(service.isReconnecting, isFalse);
      await tester.pump(secondRetry);
      expect(backend.sourceLoads, 3);
    });

    reconnectTest('pause cancels a scheduled reconnect', (tester) async {
      backend.emitError();
      expect(service.isReconnecting, isTrue);

      await service.pause();
      backend.emitState(audio.ProcessingState.idle);
      backend.emitError();
      await tester.pump(secondRetry);
      expect(backend.sourceLoads, 1);
      expect(service.state, PlayerState.paused);
      expect(service.isReconnecting, isFalse);
      expect(service.error, isNull);
    });

    reconnectTest('stop cancels a scheduled reconnect', (tester) async {
      backend.emitError();
      expect(service.isReconnecting, isTrue);

      await service.stop();
      await tester.pump(secondRetry);
      expect(backend.sourceLoads, 1);
      expect(service.state, PlayerState.idle);
      expect(service.isLive, isFalse);
      expect(service.isReconnecting, isFalse);
    });

    reconnectTest('playing an episode cancels a scheduled reconnect',
        (tester) async {
      backend.emitError();
      expect(service.isReconnecting, isTrue);

      downloads.local.complete(null);
      await service.playEpisode(episode);
      await tester.pump(secondRetry);
      expect(backend.loaded, Uri.parse(episode.encodedUrl));
      expect(backend.sourceLoads, 2);
      expect(service.state, PlayerState.playing);
      expect(service.isLive, isFalse);
      expect(service.isReconnecting, isFalse);
    });

    reconnectTest('selecting another live stream cancels a scheduled reconnect',
        (tester) async {
      backend.emitError();
      expect(service.isReconnecting, isTrue);

      await service.playLiveStream(alternateUrl);
      await tester.pump(secondRetry);
      expect(backend.loaded, Uri.parse(alternateUrl));
      expect(backend.sourceLoads, 2);
      expect(service.state, PlayerState.playing);
      expect(service.isReconnecting, isFalse);
    });
  });

  group('countdown sleep timer', () {
    setUp(() => service.playLiveStream('https://example.com/live'));

    testWidgets('fade respects mute and restores the selected volume',
        (tester) async {
      await service.setVolume(0.6);
      service.setSleepTimer(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(backend.volume, closeTo(0.3, 0.001));

      await service.toggleMute();
      expect(backend.volume, 0.0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(backend.volume, 0.0);
      service.cancelSleepTimer();
      expect(backend.volume, 0.0);
      await service.toggleMute();
      expect(backend.volume, 0.6);

      service.setSleepTimer(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(backend.stopVolumes.last, 0.0);
      expect(backend.volume, 0.6);
    });

    testWidgets('fades, pauses on expiry and restores the base volume',
        (tester) async {
      service.setSleepTimer(const Duration(seconds: 8));

      await tester.pump(const Duration(seconds: 3));
      expect(service.sleepTimerRemaining, const Duration(seconds: 5));
      expect(backend.volume, service.volume);

      await tester.pump(const Duration(seconds: 2));
      expect(backend.volume, closeTo(0.6, 0.001));
      expect(backend.playing, isTrue);

      await tester.pump(const Duration(seconds: 3));
      expect(backend.stopVolumes, [0.0]);
      expect(service.state, PlayerState.paused);
      expect(backend.volume, service.volume);
      expect(service.sleepTimerRemaining, isNull);
      expect(service.hasSleepTimer, isFalse);
    });

    testWidgets('cancelling during a short fade restores volume immediately',
        (tester) async {
      service.setSleepTimer(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      expect(backend.volume, closeTo(0.5, 0.001));

      service.cancelSleepTimer();
      expect(backend.volume, service.volume);
      expect(service.hasSleepTimer, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(backend.stopVolumes, isEmpty);
      expect(backend.playing, isTrue);
    });

    testWidgets('extending during a fade adds time and restores volume',
        (tester) async {
      service.setSleepTimer(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 8));
      expect(backend.volume, closeTo(0.4, 0.001));

      service.extendSleepTimer(const Duration(minutes: 5));
      expect(
          service.sleepTimerRemaining, const Duration(minutes: 5, seconds: 2));
      expect(backend.volume, service.volume);
      await tester.pump(const Duration(seconds: 3));
      expect(
          service.sleepTimerRemaining, const Duration(minutes: 4, seconds: 59));
      expect(backend.stopVolumes, isEmpty);
      expect(backend.playing, isTrue);
      service.cancelSleepTimer();
    });

    testWidgets('expiry during a source change leaves the new source paused',
        (tester) async {
      late Future<void> load;
      await tester.runAsync(() async {
        load = service.playEpisode(episode, startPosition: Duration.zero);
      });
      service.setSleepTimer(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(service.hasSleepTimer, isFalse);

      await tester.runAsync(() async {
        downloads.local.complete(null);
        await load;
      });
      expect(backend.loaded, Uri.parse(episode.encodedUrl));
      expect(service.state, PlayerState.paused);
      expect(backend.playing, isFalse);
    });
  });

  test('end-of-episode sleep timer pauses on completion and then clears',
      () async {
    downloads.local.complete(null);
    await service.playEpisode(episode);
    service.setSleepTimerEndOfEpisode();
    expect(service.sleepTimerEndOfEpisode, isTrue);
    expect(service.sleepTimerRemaining, isNull);
    expect(service.hasSleepTimer, isTrue);

    backend.processingState = audio.ProcessingState.completed;
    backend.events.add(audio.PlayerState(true, backend.processingState));
    expect(backend.playing, isFalse);
    expect(service.hasSleepTimer, isFalse);
  });

  test('end-of-episode sleep timer clears on stop and on switching to live',
      () async {
    downloads.local.complete(null);
    await service.playEpisode(episode);
    service.setSleepTimerEndOfEpisode();
    await service.stop();
    expect(service.hasSleepTimer, isFalse);

    await service.playEpisode(episode);
    service.setSleepTimerEndOfEpisode();
    await service.playLiveStream('https://example.com/live');
    expect(service.hasSleepTimer, isFalse);
    expect(backend.playing, isTrue);
    service.setSleepTimerEndOfEpisode();
    expect(service.hasSleepTimer, isFalse);
  });

  test('restore keeps the episode paused without loading audio', () async {
    const position = Duration(minutes: 12);
    const duration = Duration(hours: 1);
    var notifications = 0;
    service.addListener(() => notifications++);

    service.restoreEpisode(episode, position: position, duration: duration);
    backend.events.add(audio.PlayerState(false, audio.ProcessingState.idle));
    service.restoreEpisode(episode);

    expect(service.currentEpisode, same(episode));
    expect(service.state, PlayerState.paused);
    expect(service.position, position);
    expect(service.duration, duration);
    expect(service.isLive, isFalse);
    expect(service.error, isNull);
    expect(backend.loaded, isNull);
    expect(backend.playing, isFalse);
    expect(notifications, 1);
  });

  for (final change in ['resume', 'seek', 'completed', 'reset']) {
    test('delayed sync after restoration handles $change', () async {
      final storage = StorageService();
      const original = Duration(minutes: 10);
      const synced = Duration(minutes: 52);
      const chosen = Duration(minutes: 23);
      await saveProgress(original);
      await storage.linkSync('test', []);
      final state = storage.syncState!;
      final key = 'progress:${episode.id}';
      final timestamp = state.records[key]!.changedAt + 10000;
      final remote =
          (await storage.getProgress(episode.id))!.copyWith(position: synced);
      final pending = Completer<List<SyncRecord>>();
      final sync = pending.future.then((records) => storage.mergeSync(
            state.device,
            {'relay': records},
            {'relay'},
          ));
      downloads.local.complete(null);
      service.restoreEpisode(episode, position: original);
      if (change == 'seek') await service.seek(chosen);
      pending.complete([
        SyncRecord(SyncField.progress, episode.id, remote.toJson(), timestamp,
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
        if (change == 'completed')
          SyncRecord(SyncField.completed, episode.id, true, timestamp + 1,
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
        if (change == 'reset')
          SyncRecord(SyncField.progressReset, '', true, timestamp + 1,
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
      ]);
      await sync;
      final expected = switch (change) {
        'resume' => synced,
        'seek' => chosen,
        _ => Duration.zero,
      };
      expect(service.position, expected);
      await service.play();
      expect(backend.position, expected);
      if (change == 'resume') {
        await saveProgress(service.position);
        final outbound = storage.syncState!.records[key]!;
        expect(outbound.device, state.device);
        expect((outbound.value as Map)['position'], synced.inMilliseconds);
        await storage.mergeSync(state.device, {
          'relay': [
            SyncRecord(
                SyncField.progress,
                episode.id,
                remote.copyWith(position: original).toJson(),
                outbound.changedAt + 1,
                'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'),
          ],
        }, {
          'relay'
        });
        expect(service.position, synced);
        expect(backend.position, synced);
      }
    });
  }

  test('play loads a restored episode at its saved position', () async {
    const position = Duration(minutes: 12);
    downloads.local.complete(null);
    service.restoreEpisode(episode, position: position);

    await service.play();

    expect(backend.loaded, Uri.parse(episode.encodedUrl));
    expect(backend.position, position);
    expect(service.state, PlayerState.playing);
  });

  test('seeking before play changes where the restored episode starts',
      () async {
    const position = Duration(minutes: 23);
    downloads.local.complete(null);
    service.restoreEpisode(episode, position: const Duration(minutes: 12));

    await service.seek(position);
    expect(service.position, position);
    expect(backend.loaded, isNull);
    expect(backend.position, Duration.zero);

    await service.play();
    expect(backend.position, position);
  });

  test(
      'selecting the restored episode from the library preserves a deliberate seek',
      () async {
    downloads.local.complete(null);
    const chosen = Duration(minutes: 23);
    service.restoreEpisode(episode, position: const Duration(minutes: 10));
    await service.seek(chosen);
    await saveProgress(const Duration(minutes: 52));
    await service.playEpisode(episode, showEpisodes: [episode]);
    expect(backend.position, chosen);
  });

  test('playback saves the episode and clears it on live, stop and completion',
      () async {
    final storage = StorageService();
    downloads.local.complete(null);

    await service.playEpisode(episode);
    await (await SharedPreferences.getInstance()).reload();
    expect((await storage.getLastPlayedEpisode())?.toJson(), episode.toJson());

    await service.playLiveStream('https://example.com/live');
    expect(await storage.getLastPlayedEpisode(), isNull);
    service.restoreEpisode(episode);
    expect(service.isLive, isTrue);
    expect(service.currentEpisode, isNull);

    await service.playEpisode(episode);
    await service.stop();
    expect(await storage.getLastPlayedEpisode(), isNull);

    await service.playEpisode(episode);
    backend.events
        .add(audio.PlayerState(true, audio.ProcessingState.completed));
    expect(await storage.getLastPlayedEpisode(), isNull);
  });

  test('the opt-in is persisted, observable, and cleared with app state',
      () async {
    final storage = StorageService();
    final changes = <bool>[];
    void listener() => changes.add(storage.autoDownloadListenable.value);
    storage.autoDownloadListenable.addListener(listener);
    addTearDown(() => storage.autoDownloadListenable.removeListener(listener));

    await storage.setAutoDownloadEnabled(true);
    expect(
        (await SharedPreferences.getInstance())
            .getBool('auto_download_enabled'),
        isTrue);
    await storage.initialize();
    expect(storage.autoDownloadEnabled, isTrue);

    await storage.clearAllAppState();
    expect(storage.autoDownloadEnabled, isFalse);
    expect(changes, [true, false]);
  });

  test('archive playback leaves auto-download off by default', () async {
    expect(StorageService().autoDownloadEnabled, isFalse);
    downloads.local.complete(null);

    await service.playEpisode(episode);

    expect(backend.loaded, Uri.parse(episode.encodedUrl));
    expect(downloads.autoDownloads, isEmpty);
  });

  test(
      'archive playback queues its download without waiting for the audio to finish',
      () async {
    await StorageService().setAutoDownloadEnabled(true);
    final lookup =
        service.playEpisode(episode, startPosition: const Duration(minutes: 4));
    downloads.local.complete(null);
    await lookup.timeout(const Duration(seconds: 3));

    expect(backend.loaded, Uri.parse(episode.encodedUrl));
    expect(backend.position, const Duration(minutes: 4));
    expect(backend.playback.isCompleted, isFalse);
    expect(downloads.autoDownloads, [episode.id]);
    expect(service.isPlaying, isTrue);

    backend.events
        .add(audio.PlayerState(true, audio.ProcessingState.buffering));
    expect(service.state, PlayerState.buffering);
    expect(service.isPlaying, isFalse);
    backend.events
        .add(audio.PlayerState(true, audio.ProcessingState.completed));
    expect(service.state, PlayerState.idle);
    expect(service.currentEpisode, isNull);
  });

  test(
      'offline playback restores the saved position without a network download',
      () async {
    await StorageService().setAutoDownloadEnabled(true);
    const resume = Duration(minutes: 12);
    await saveProgress(resume);
    downloads.local.complete('/offline/mix.mp3');
    await service.playEpisode(episode);
    expect(backend.loaded, Uri.file('/offline/mix.mp3'));
    expect(backend.position, resume);
    expect(downloads.autoDownloads, isEmpty);
  });

  test('replay starts at zero when saved progress is completed', () async {
    await saveProgress(const Duration(minutes: 59, seconds: 45),
        isCompleted: true);
    downloads.local.complete(null);

    await service.playEpisode(episode);

    expect(backend.lastInitialPosition, isNull);
    expect(backend.position, Duration.zero);
    expect(service.isPlaying, isTrue);
  });

  test('replay starts at zero when the episode is marked completed', () async {
    await saveProgress(const Duration(minutes: 59, seconds: 45));
    await StorageService().markEpisodeCompleted(episode.id);
    downloads.local.complete(null);

    await service.playEpisode(episode);

    expect(backend.lastInitialPosition, isNull);
    expect(backend.position, Duration.zero);
    expect(service.isPlaying, isTrue);
  });

  test('unplayed episodes omit initialPosition when loading audio source',
      () async {
    downloads.local.complete(null);

    await service.playEpisode(episode);

    expect(backend.lastInitialPosition, isNull);
    expect(backend.position, Duration.zero);
    expect(service.isPlaying, isTrue);
  });

  test('replay uses an explicit start position for a completed episode',
      () async {
    const start = Duration(minutes: 4);
    await saveProgress(const Duration(minutes: 59, seconds: 45),
        isCompleted: true);
    downloads.local.complete(null);

    await service.playEpisode(episode, startPosition: start);

    expect(backend.position, start);
  });

  test('a pending local lookup cannot replace a newer live selection',
      () async {
    final first = service.playEpisode(episode);
    await service.playLiveStream('https://example.com/live');
    downloads.local.complete('/offline/mix.mp3');
    await first;
    expect(backend.loaded, Uri.parse('https://example.com/live'));
    expect(service.isLive, isTrue);
    expect(downloads.autoDownloads, isEmpty);
  });

  test('switching between archive and live stops the prior source first',
      () async {
    downloads.local.complete(null);
    await service.playEpisode(episode);
    expect(backend.stopVolumes, isEmpty);
    expect(service.isPlaying, isTrue);
    expect(service.isLive, isFalse);

    // Archive -> Live stops the archive player before loading live.
    await service.playLiveStream('https://example.com/live');
    expect(backend.stopVolumes, hasLength(1));
    expect(backend.loaded, Uri.parse('https://example.com/live'));
    expect(service.isLive, isTrue);
    expect(service.isPlaying, isTrue);

    // Live -> Archive stops the live stream before loading the episode.
    await service.playEpisode(episode);
    expect(backend.stopVolumes, hasLength(2));
    expect(backend.loaded, Uri.parse(episode.encodedUrl));
    expect(service.isLive, isFalse);
    expect(service.currentEpisode?.id, episode.id);
    expect(service.isPlaying, isTrue);
  });

  test('web playback does not get stuck loading on stalled buffering events',
      () async {
    var now = DateTime(2026, 11, 18, 6, 16);
    final webBackend = _AudioBackend();
    final webDownloads = _Downloads();
    webDownloads.local.complete(null);
    final webService = AudioPlayerService(
      player: webBackend,
      downloads: webDownloads,
      now: () => now,
      isWeb: true,
    );
    addTearDown(webService.dispose);

    await webService.playLiveStream('https://example.com/live');
    await webService.playEpisode(episode);
    expect(webService.state, PlayerState.playing);
    expect(webService.isLoading, isFalse);

    // Simulate just_audio_web firing HTML5 `stalled` -> ProcessingState.buffering
    // while audio continues playing without ever firing `canplaythrough`.
    webBackend.processingState = audio.ProcessingState.buffering;
    webBackend.events
        .add(audio.PlayerState(true, audio.ProcessingState.buffering));
    expect(webService.state, PlayerState.playing);
    expect(webService.isPlaying, isTrue);
    expect(webService.isLoading, isFalse);

    // Pausing still transitions cleanly to paused.
    await webService.pause();
    expect(webService.state, PlayerState.paused);
    expect(webService.isPlaying, isFalse);
  });

  test('normalizeStreamUrl upgrades Bassdrive archive HTTP links to HTTPS', () {
    expect(
      AudioPlayerService.normalizeStreamUrl(
        'http://archives.bassdrivearchive.com/1%20-%20Monday/Show/mix.mp3',
      ),
      'https://archives.bassdrivearchive.com/1%20-%20Monday/Show/mix.mp3',
    );
    expect(
      AudioPlayerService.normalizeStreamUrl(
          'https://bassdrive.radioca.st/stream'),
      'https://bassdrive.radioca.st/stream',
    );
  });
}

class _AudioBackend extends Fake implements audio.AudioPlayer {
  final events = StreamController<audio.PlayerState>.broadcast(sync: true);
  final positions = StreamController<Duration>.broadcast(sync: true);
  final _icyEvents = StreamController<audio.IcyMetadata?>.broadcast(sync: true);
  final _errors = StreamController<audio.PlayerException>.broadcast(sync: true);
  final playback = Completer<void>();
  Uri? loaded;
  int sourceLoads = 0;
  int loadFailures = 0;
  int playFailures = 0;
  String? icyTitleOnLoad;
  @override
  audio.AudioSource? audioSource;

  @override
  Stream<audio.PlayerState> get playerStateStream => events.stream;
  @override
  Stream<audio.PlayerEvent> get playerEventStream => events.stream.map(
        (state) => audio.PlayerEvent(
          playing: state.playing,
          playbackEvent:
              audio.PlaybackEvent(processingState: state.processingState),
        ),
      );
  @override
  Stream<audio.IcyMetadata?> get icyMetadataStream => _icyEvents.stream;
  @override
  audio.IcyMetadata? icyMetadata;

  void emitIcy(String? title) {
    icyMetadata = title == null
        ? null
        : audio.IcyMetadata(
            info: audio.IcyInfo(title: title, url: null), headers: null);
    _icyEvents.add(icyMetadata);
  }

  void emitError() =>
      _errors.add(audio.PlayerException(1, 'stream dropped', 0));

  void emitState(audio.ProcessingState state) {
    processingState = state;
    events.add(audio.PlayerState(playing, state));
  }

  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<audio.PlayerException> get errorStream => _errors.stream;
  @override
  Duration position = Duration.zero;
  @override
  Duration get duration => const Duration(hours: 1);
  @override
  audio.ProcessingState processingState = audio.ProcessingState.ready;
  @override
  bool playing = false;
  @override
  double volume = 1.0;
  final pauseVolumes = <double>[];
  final stopVolumes = <double>[];
  Completer<void>? pendingStop;
  Duration? lastInitialPosition;

  @override
  Future<Duration?> setAudioSource(audio.AudioSource source,
      {bool preload = true,
      int? initialIndex,
      Duration? initialPosition}) async {
    sourceLoads++;
    lastInitialPosition = initialPosition;
    if (loadFailures > 0) {
      loadFailures--;
      throw audio.PlayerException(2, 'load failed', 0);
    }
    loaded = (source as audio.UriAudioSource).uri;
    audioSource = source;
    position = initialPosition ?? Duration.zero;
    processingState = audio.ProcessingState.ready;
    if (icyTitleOnLoad != null) emitIcy(icyTitleOnLoad);
    return duration;
  }

  @override
  Future<void> play() {
    playing = true;
    events.add(audio.PlayerState(true, processingState));
    if (playFailures > 0) {
      playFailures--;
      return Future.error(audio.PlayerException(3, 'play failed', 0));
    }
    return playback.future;
  }

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume;
  }

  @override
  Future<void> pause() async {
    pauseVolumes.add(volume);
    playing = false;
    await Future<void>.value();
    events.add(audio.PlayerState(false, processingState));
  }

  @override
  Future<void> stop() async {
    stopVolumes.add(volume);
    playing = false;
    emitState(audio.ProcessingState.idle);
    await pendingStop?.future;
  }

  @override
  Future<void> dispose() async {
    playback.complete();
    await events.close();
    await positions.close();
    await _icyEvents.close();
    await _errors.close();
  }
}

class _Downloads extends Fake implements DownloadService {
  @override
  Map<String, DownloadedEpisode> get downloadedEpisodes => {};

  final local = Completer<String?>();
  final autoDownloads = <String>[];

  @override
  Future<String?> getLocalPath(String episodeId) => local.future;

  @override
  void cancelAutoDownloads() {}

  @override
  Future<void> downloadEpisode(Episode episode,
      {DownloadType type = DownloadType.manual}) async {
    expect(type, DownloadType.auto);
    autoDownloads.add(episode.id);
  }
}
