import 'dart:async';
import 'dart:convert';

import 'package:bassdrive_radio/models/api_response.dart';
import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/scheduled_show.dart';
import 'package:bassdrive_radio/services/api_service.dart';
import 'package:bassdrive_radio/services/archive_controller.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Cache extends Fake implements StorageService {
  CachedArchive? saved;
  int writes = 0;

  @override
  Future<CachedArchive?> getCachedArchiveEntry() async => saved;

  @override
  Future<void> saveCachedArchive(ApiResponse response,
      {DateTime? fetchedAt}) async {
    writes++;
    saved = CachedArchive(
      response: ApiResponse.fromJson(jsonDecode(jsonEncode(response.toJson()))),
      fetchedAt: fetchedAt,
    );
  }
}

class _Api extends Fake implements ApiService {
  final manifests = <Completer<ApiResponse>>[];
  final days = <String, List<Completer<ArchiveDay>>>{};
  final schedules = <String, Completer<List<ScheduledShow>>>{};

  @override
  Future<List<ScheduledShow>> fetchSchedule(String url) {
    final result = Completer<List<ScheduledShow>>();
    schedules[url] = result;
    return result.future;
  }

  @override
  Future<ApiResponse> fetchArchive() {
    final result = Completer<ApiResponse>();
    manifests.add(result);
    return result.future;
  }

  @override
  Future<ArchiveDay> fetchArchiveDay(String day, String url) {
    final result = Completer<ArchiveDay>();
    days.putIfAbsent(day, () => []).add(result);
    return result.future;
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 3, 10);
  final stale = now.subtract(const Duration(hours: 1));
  ArchiveDay day(String name) => ArchiveDay(day: name, shows: []);
  ApiResponse manifest(DateTime version) => ApiResponse(
        archive: {},
        live: 'live',
        archiveDayUrls: const {'Monday': 'mon', 'Friday': 'fri'},
        updated: version,
      );
  late _Cache cache;
  late _Api api;
  ArchiveController create() {
    final controller =
        ArchiveController(api: api, storage: cache, now: () => now);
    addTearDown(controller.dispose);
    return controller;
  }

  setUp(() {
    cache = _Cache();
    api = _Api();
  });

  test('fresh cache publishes radio while the schedule and a day load together',
      () async {
    cache.saved = CachedArchive(
      response: ApiResponse(
        archive: const {},
        live: 'live',
        scheduleUrl: 'schedule',
        archiveDayUrls: const {'Monday': 'mon'},
      ),
      fetchedAt: now,
    );
    final controller = create();
    await controller.load();
    expect(controller.data!.live, 'live');
    expect(api.manifests, isEmpty);
    final monday = controller.ensureDayLoaded('Monday');
    api.schedules['schedule']!.complete([
      ScheduledShow(
        name: 'Live slot',
        start: now,
        end: now.add(const Duration(hours: 1)),
      ),
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.data!.schedule.single.name, 'Live slot');
    expect(cache.writes, 0);
    api.days['Monday']!.single.complete(day('Monday'));
    await monday;
    expect(cache.saved!.response.schedule.single.name, 'Live slot');
    expect(cache.saved!.response.archive.keys, ['Monday']);
    expect(cache.writes, 1);
  });

  test(
      'fresh partial cache loads lazily, retries failures and survives restart',
      () async {
    cache.saved = CachedArchive(response: manifest(stale), fetchedAt: now);
    final controller = create();
    await controller.load();
    expect(api.manifests, isEmpty);
    expect(api.days, isEmpty);
    final batch = controller.ensureAllDaysLoaded();
    final duplicate = controller.ensureDayLoaded('Friday');
    await Future<void>.delayed(Duration.zero);
    api.days['Monday']!.single.complete(day('Monday'));
    api.days['Friday']!.single.completeError(StateError('offline'));
    await Future.wait([batch, duplicate]);
    expect(controller.failedDays, {'Friday'});
    expect(controller.data!.archive.keys, ['Monday']);
    expect(cache.writes, 1);

    final retry = controller.ensureAllDaysLoaded();
    await Future<void>.delayed(Duration.zero);
    api.days['Friday']!.last.complete(day('Friday'));
    await retry;
    expect(controller.failedDays, isEmpty);
    expect(api.days['Monday'], hasLength(1));
    final restarted = create();
    await restarted.load();
    expect(restarted.data!.hasAllArchiveDays, isTrue);
    expect(restarted.fetchedAt, now);
  });

  test('a successful full week is serialized once', () async {
    cache.saved = CachedArchive(response: manifest(now), fetchedAt: now);
    final controller = create();
    await controller.load();
    final batch = controller.ensureAllDaysLoaded();
    await Future<void>.delayed(Duration.zero);
    api.days['Monday']!.single.complete(day('Monday'));
    await Future<void>.delayed(Duration.zero);
    expect(cache.writes, 0);
    api.days['Friday']!.single.complete(day('Friday'));
    await batch;
    expect(cache.writes, 1);
    expect(cache.saved!.response.hasAllArchiveDays, isTrue);
  });

  test('a failed manual refresh keeps good days and retries only failures',
      () async {
    cache.saved = CachedArchive(
      response: manifest(stale).withArchiveDays({
        'Monday': day('Monday'),
        'Friday': day('Friday'),
      }),
      fetchedAt: now,
    );
    final controller = create();
    await controller.load();
    final refresh = controller.refresh(loadAllDays: true);
    api.manifests.single.complete(manifest(stale));
    await Future<void>.delayed(Duration.zero);
    api.days['Monday']!.single.complete(day('Monday'));
    api.days['Friday']!.single.completeError(StateError('offline'));
    await refresh;
    expect(controller.failedDays, {'Friday'});
    expect(cache.saved!.response.hasAllArchiveDays, isTrue);
    expect(cache.writes, 1);
    final retry = controller.ensureAllDaysLoaded();
    await Future<void>.delayed(Duration.zero);
    api.days['Friday']!.last.complete(day('Friday'));
    await retry;
    expect(controller.failedDays, isEmpty);
    expect(api.days['Monday'], hasLength(1));
  });

  test('offline startup keeps stale data and its original timestamp', () async {
    cache.saved = CachedArchive(response: manifest(stale), fetchedAt: stale);
    final controller = create();
    final loading = controller.load();
    await Future<void>.delayed(Duration.zero);
    expect(controller.isFresh, isFalse);
    expect(controller.data, isNotNull);
    api.manifests.single.completeError(StateError('offline'));
    await loading;
    expect(controller.refreshFailed, isTrue);
    expect(controller.isLoading, isFalse);
    expect(cache.writes, 0);
  });

  for (final dayFirst in [true, false]) {
    test('same manifest retains concurrent results with dayFirst=$dayFirst',
        () async {
      cache.saved = CachedArchive(
        response: manifest(stale).withArchiveDays({'Monday': day('Monday')}),
        fetchedAt: stale,
      );
      final controller = create();
      final loading = controller.load();
      await Future<void>.delayed(Duration.zero);
      final friday = controller.ensureDayLoaded('Friday');
      await Future<void>.delayed(Duration.zero);
      if (dayFirst) {
        api.days['Friday']!.single.complete(day('Friday'));
        await friday;
      }
      api.manifests.single.complete(manifest(stale));
      await loading;
      if (!dayFirst) api.days['Friday']!.single.complete(day('Friday'));
      await friday;
      expect(controller.loadingDays, isEmpty);
      expect(controller.data!.hasAllArchiveDays, isTrue);
      expect(cache.saved!.response.hasAllArchiveDays, isTrue);
    });
  }

  test('older manifest and day cannot replace or unlink newer requests',
      () async {
    cache.saved = CachedArchive(response: manifest(stale), fetchedAt: stale);
    final controller = create();
    final first = controller.load();
    await Future<void>.delayed(Duration.zero);
    final oldDay = controller.ensureDayLoaded('Friday');
    await Future<void>.delayed(Duration.zero);
    final latest = controller.refresh();
    api.manifests.last.complete(manifest(now));
    await latest;
    api.manifests.first.complete(manifest(stale));
    api.days['Friday']!.first.complete(day('Friday'));
    await Future.wait([first, oldDay]);
    expect(controller.data!.updated, now);
    expect(controller.loadingDays, {'Friday'});
    final pending = controller.ensureDayLoaded('Friday');
    expect(api.days['Friday'], hasLength(2));
    final fresh = day('Friday');
    api.days['Friday']!.last.complete(fresh);
    await pending;
    expect(controller.data!.archive['Friday'], same(fresh));
  });
}
