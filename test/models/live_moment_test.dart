import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/live_moment.dart';
import 'package:bassdrive_radio/models/scheduled_show.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/models/show_index.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime.utc(2026, 12, 4, 23, 30);
  final saved = start.add(const Duration(minutes: 42));
  final slot = ScheduledShow(
      name: 'The Shift',
      start: start,
      end: start.add(const Duration(hours: 2)));
  final moment = LiveMoment.capture(saved, 'Live title', [slot]);
  final recordings = [
    for (final id in ['a', 'b', 'c'])
      Episode(
          name: '[2026.12.0${id == 'c' ? 5 : 4}] $id',
          show: 'Shift with DJ',
          url: id,
          encodedUrl: id)
  ];
  ShowIndex index(int count) => ShowIndex({
        'Friday': ArchiveDay(day: 'Friday', shows: [
          Show(
              name: 'Shift with DJ', episodes: recordings.take(count).toList()),
        ])
      });

  test(
      'a delayed midnight broadcast matches its start date and keeps ambiguity',
      () {
    expect(moment.suggestions(index(0)), isEmpty);
    expect(moment.suggestions(index(1)), [recordings.first]);
    expect(moment.suggestions(index(3)), unorderedEquals(recordings.take(2)));
    expect(moment.offset(recordings.first),
        const Duration(minutes: 41, seconds: 50));
    expect(
        moment.offset(recordings.first, duration: const Duration(minutes: 30)),
        const Duration(seconds: 1799));
  });

  test('manual selection, adjustment and note survive restart without metadata',
      () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.initialize();
    final unknown = LiveMoment.capture(saved.toLocal(), null, []);
    await storage.saveMoment(unknown);
    expect(unknown.suggestions(index(3)), isEmpty);
    expect(unknown.offset(recordings.first), Duration.zero);
    await storage.saveMoment(unknown
      ..selection = recordings.last
      ..note = 'track'
      ..adjustment = 80);
    await storage.initialize();
    final restored = storage.moments.single;
    expect(restored.time, saved);
    expect(restored.note, 'track');
    expect(restored.selection!.id, 'c');
    expect(restored.offset(recordings.last), const Duration(seconds: 80));
    expect(await storage.getAllProgress(), isEmpty);
    await storage.saveMoment(restored, delete: true);
    expect(storage.moments, isEmpty);
  });
}
