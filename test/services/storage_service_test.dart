import 'package:bassdrive_radio/models/api_response.dart';
import 'package:bassdrive_radio/models/archive_day.dart';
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
}
