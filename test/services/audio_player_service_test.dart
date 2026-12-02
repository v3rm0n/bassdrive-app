import 'dart:async';

import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:bassdrive_radio/services/download_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as audio;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late _AudioBackend backend;
  late _Downloads downloads;
  late AudioPlayerService service;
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

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().initialize();
    backend = _AudioBackend();
    downloads = _Downloads();
    service = AudioPlayerService(
      player: backend,
      downloads: downloads,
      now: () => binding.clock.now(),
    );
  });
  tearDown(() => service.dispose());

  group('countdown sleep timer', () {
    setUp(() => service.playLiveStream('https://example.com/live'));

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
      expect(backend.pauseVolumes, [0.0]);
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
      expect(backend.pauseVolumes, isEmpty);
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
      expect(backend.pauseVolumes, isEmpty);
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

    expect(backend.position, Duration.zero);
    expect(service.isPlaying, isTrue);
  });

  test('replay starts at zero when the episode is marked completed', () async {
    await saveProgress(const Duration(minutes: 59, seconds: 45));
    await StorageService().markEpisodeCompleted(episode.id);
    downloads.local.complete(null);

    await service.playEpisode(episode);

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
  final playback = Completer<void>();
  Uri? loaded;
  @override
  audio.AudioSource? audioSource;

  @override
  Stream<audio.PlayerState> get playerStateStream => events.stream;
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<audio.PlayerException> get errorStream => const Stream.empty();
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

  @override
  Future<Duration?> setAudioSource(audio.AudioSource source,
      {bool preload = true,
      int? initialIndex,
      Duration? initialPosition}) async {
    loaded = (source as audio.UriAudioSource).uri;
    audioSource = source;
    position = initialPosition ?? Duration.zero;
    return duration;
  }

  @override
  Future<void> play() {
    playing = true;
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
    playing = false;
  }

  @override
  Future<void> dispose() async {
    playback.complete();
    await events.close();
  }
}

class _Downloads extends Fake implements DownloadService {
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
