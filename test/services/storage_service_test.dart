import 'package:bassdrive_radio/models/api_response.dart';
import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();

  test('playback volume defaults, clamps, persists and resets', () async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    expect(storage.playbackVolume, 1.0);

    await storage.setPlaybackVolume(-0.2);
    expect(storage.playbackVolume, 0.0);
    await storage.setPlaybackVolume(1.2);
    expect(storage.playbackVolume, 1.0);

    await Future.wait([
      storage.setPlaybackVolume(0.7),
      storage.setPlaybackVolume(0.35),
    ]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getDouble('playback_volume'), 0.35);
    await storage.initialize();
    expect(storage.playbackVolume, 0.35);

    await storage.clearAllAppState();
    expect(prefs.containsKey('playback_volume'), isFalse);
    expect(storage.playbackVolume, 1.0);
    SharedPreferences.setMockInitialValues({'playback_volume': -0.5});
    await storage.initialize();
    expect(storage.playbackVolume, 0.0);
  });

  test('end-of-episode behavior persists, notifies and resets to Stop',
      () async {
    SharedPreferences.setMockInitialValues({
      'end_of_episode_behavior': 'unknown',
    });
    await storage.initialize();
    expect(storage.endOfEpisodeBehavior, EndOfEpisodeBehavior.stop);

    final changes = <EndOfEpisodeBehavior>[];
    final setting = storage.endOfEpisodeBehaviorListenable;
    void listener() => changes.add(setting.value);
    setting.addListener(listener);
    addTearDown(() => setting.removeListener(listener));

    await storage.setEndOfEpisodeBehavior(EndOfEpisodeBehavior.nextInShow);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getString('end_of_episode_behavior'), 'nextInShow');
    await storage.initialize();
    expect(storage.endOfEpisodeBehavior, EndOfEpisodeBehavior.nextInShow);

    await storage.clearAllAppState();
    expect(prefs.containsKey('end_of_episode_behavior'), isFalse);
    expect(storage.endOfEpisodeBehavior, EndOfEpisodeBehavior.stop);
    expect(changes, [EndOfEpisodeBehavior.nextInShow, EndOfEpisodeBehavior.stop]);
  });

  test('the archive cache can be saved, loaded and cleared with app state',
      () async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    expect(await storage.getCachedArchive(), isNull);

    final response = ApiResponse(
      live: 'https://example.com/live',
      archive: {'Monday': ArchiveDay(day: 'Monday', shows: [])},
      updated: DateTime.utc(2026, 3, 19),
    );
    await storage.saveCachedArchive(response);
    await (await SharedPreferences.getInstance()).reload();
    expect((await storage.getCachedArchive())?.toJson(), response.toJson());

    await storage.clearAllAppState();
    expect(await storage.getCachedArchive(), isNull);
  });

  test('archive cache tracks hourly freshness and resets with app state',
      () async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();

    final response = ApiResponse(
      live: 'https://example.com/live',
      archive: {'Monday': ArchiveDay(day: 'Monday', shows: [])},
      updated: DateTime.utc(2026, 12, 3, 5),
    );
    final fetchedAt = DateTime.utc(2026, 12, 3, 6, 0);
    await storage.saveCachedArchive(response, fetchedAt: fetchedAt);
    await (await SharedPreferences.getInstance()).reload();

    final entry = await storage.getCachedArchiveEntry();
    expect(entry, isNotNull);
    expect(entry!.fetchedAt, fetchedAt);
    expect(
      entry.isFresh(now: DateTime.utc(2026, 12, 3, 6, 59, 59)),
      isTrue,
    );
    expect(
      entry.isFresh(now: DateTime.utc(2026, 12, 3, 7, 0, 0)),
      isFalse,
    );
    expect(
      entry.isFresh(now: DateTime.utc(2026, 12, 3, 5, 30, 0)),
      isFalse,
    );

    await storage.clearAllAppState();
    expect(await storage.getCachedArchiveEntry(), isNull);
  });

  test('malformed archive cache entries are treated as cache misses', () async {
    for (final entry in ['{invalid', '{"live":"stream","archive":[]}', 123]) {
      SharedPreferences.setMockInitialValues({
        'cached_archive_response': entry,
      });
      await storage.initialize();
      expect(await storage.getCachedArchive(), isNull);
    }
  });

  test('malformed last played entries are treated as missing episodes',
      () async {
    for (final entry in ['{invalid', '[]', '{"name":"Mix"}', 123]) {
      SharedPreferences.setMockInitialValues({'last_played_episode': entry});
      await storage.initialize();
      expect(await storage.getLastPlayedEpisode(), isNull);
    }
  });

  test('followed shows load from preferences and notify on changes', () async {
    SharedPreferences.setMockInitialValues({
      'followed_shows': ['Saved show'],
    });
    await storage.initialize();
    expect(storage.isShowFollowedSync('Saved show'), isTrue);
    expect(await storage.isShowFollowed('Other show'), isFalse);

    final snapshots = <bool>[];
    void listener() => snapshots.add(storage.isShowFollowedSync('Other show'));
    storage.followedShowsListenable.addListener(listener);
    addTearDown(() => storage.followedShowsListenable.removeListener(listener));

    await storage.followShow('Other show');
    await storage.followShow('Other show');
    await storage.unfollowShow('Other show');
    await storage.unfollowShow('Other show');
    await storage.toggleFollowShow('Other show');
    expect(snapshots, [true, false, true]);

    final ids = await storage.getFollowedShowIds();
    expect(ids, {'Saved show', 'Other show'});
    ids.clear();
    expect(storage.isShowFollowedSync('Other show'), isTrue);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await storage.initialize();
    expect(await storage.getFollowedShowIds(), {'Saved show', 'Other show'});
    expect(snapshots, [true, false, true]);
  });

  test('clearing app state removes followed shows and notifies listeners',
      () async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    await storage.followShow('Saved show');
    final before = storage.followedShowsListenable.value;

    await Future.wait([
      storage.followShow('Another show'),
      storage.clearAllAppState(),
    ]);

    expect(storage.followedShowsListenable.value, before + 2);
    expect(storage.isShowFollowedSync('Saved show'), isFalse);
    expect(await storage.getFollowedShowIds(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.containsKey('followed_shows'), isFalse);
  });

  test('progress mutations notify and resets clear the last played episode',
      () async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    final episode = Episode(
      name: 'Mix',
      show: 'Show',
      url: 'https://example.com/mix.mp3',
      encodedUrl: 'https://example.com/mix.mp3',
    );
    var notifications = 0;
    void listener() => notifications++;
    storage.progressListenable.addListener(listener);
    addTearDown(() => storage.progressListenable.removeListener(listener));

    await storage.saveProgress(ListeningProgress(
      episodeId: episode.id,
      episodeName: episode.name,
      showName: episode.show,
      position: const Duration(minutes: 3),
      lastPlayed: DateTime.utc(2026, 12, 2),
    ));
    await storage.markEpisodeCompleted(episode.id);
    expect((await storage.getRecentProgress()).single.isCompleted, isTrue);
    await storage.clearProgress(episode.id);
    await storage.saveLastPlayedEpisode(episode);
    await storage.clearAllProgress();
    expect(await storage.getLastPlayedEpisode(), isNull);
    await storage.saveLastPlayedEpisode(episode);
    await storage.clearAllAppState();
    expect(await storage.getLastPlayedEpisode(), isNull);
    expect(notifications, 5);
  });
}
