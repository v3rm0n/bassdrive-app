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
