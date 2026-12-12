import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/api_response.dart';
import 'api_service.dart';
import 'storage_service.dart';

class ArchiveController extends ChangeNotifier {
  ArchiveController({
    required this.api,
    required this.storage,
    this.now = DateTime.now,
  });

  final ApiService api;
  final StorageService storage;
  final DateTime Function() now;

  CachedArchive? _snapshot;
  ApiResponse? get data => _snapshot?.response;
  DateTime? get fetchedAt => _snapshot?.fetchedAt;
  bool get isFresh => _snapshot?.isFresh(now: now()) ?? false;
  bool _refreshing = false;
  bool get isRefreshing => _refreshing;
  bool get isLoading => data == null && _refreshing;
  bool _refreshFailed = false;
  bool get refreshFailed => _refreshFailed;

  int _request = 0;
  int _generation = 0;
  int get generation => _generation;
  final _pending = <String, Future<void>>{};
  final _failed = <String>{};
  Set<String> get loadingDays => Set.unmodifiable(_pending.keys);
  Set<String> get failedDays => Set.unmodifiable(_failed);

  bool _disposed = false;
  bool _dirty = false;
  Future<void> _writes = Future.value();

  Future<void> load() async {
    final request = ++_request;
    _refreshing = true;
    _refreshFailed = false;
    notifyListeners();
    final cached = await storage.getCachedArchiveEntry();
    if (_disposed || request != _request) return;
    if (cached != null && data == null) {
      _snapshot = cached;
      _refreshing = !isFresh;
      notifyListeners();
      if (!_refreshing) {
        final url = cached.response.scheduleUrl;
        if (url != null && cached.response.schedule.isEmpty) {
          unawaited(_loadSchedule(url, request));
        }
        return;
      }
    }
    await _fetch(request);
  }

  Future<void> refresh({String? activeDay, bool loadAllDays = false}) async {
    final request = ++_request;
    _refreshing = true;
    _refreshFailed = false;
    notifyListeners();
    await _fetch(request, persist: false);
    if (_disposed || request != _request || refreshFailed) return;
    if (loadAllDays) {
      await _loadDays(data!.archiveDayUrls.keys, reload: true);
    } else if (activeDay != null) {
      await _loadDay(activeDay, reload: true);
    }
    await _persistIfIdle();
  }

  Future<void> _fetch(int request, {bool persist = true}) async {
    final ApiResponse fetched;
    try {
      fetched = await api.fetchArchive();
    } catch (_) {
      if (_disposed || request != _request) return;
      _refreshing = false;
      _refreshFailed = true;
      notifyListeners();
      return;
    }
    if (_disposed || request != _request) return;

    // Read the latest snapshot because days can finish during a refresh.
    final previous = data;
    final unchanged = previous != null &&
        fetched.archive.isEmpty &&
        fetched.updated != null &&
        fetched.updated == previous.updated &&
        mapEquals(fetched.archiveDayUrls, previous.archiveDayUrls);
    final interrupted = unchanged ? const <String>[] : _pending.keys.toList();
    if (!unchanged) {
      _generation++;
      _pending.clear();
      _failed.clear();
    }
    var next = unchanged ? fetched.withArchiveDays(previous.archive) : fetched;
    final scheduleUrl = fetched.scheduleUrl;
    if (scheduleUrl != null &&
        fetched.schedule.isEmpty &&
        previous != null &&
        previous.schedule.isNotEmpty) {
      next = next.withSchedule(previous.schedule);
    }
    _snapshot = CachedArchive(response: next, fetchedAt: now().toUtc());
    _dirty = true;
    _refreshing = false;
    notifyListeners();
    // Radio and the archive can be used while the optional schedule loads.
    if (scheduleUrl != null) {
      unawaited(_loadSchedule(scheduleUrl, request));
    }
    for (final day in interrupted) {
      unawaited(ensureDayLoaded(day));
    }
    if (persist) await _persistIfIdle();
  }

  Future<void> _loadSchedule(String url, int request) async {
    try {
      final slots = await api.fetchSchedule(url);
      if (_disposed || request != _request) return;
      _snapshot = CachedArchive(
        response: data!.withSchedule(slots),
        fetchedAt: fetchedAt,
      );
      _dirty = true;
      notifyListeners();
      await _persistIfIdle();
    } catch (error) {
      debugPrint('Keeping saved schedule after fetch failed: $error');
    }
  }

  Future<void> ensureDayLoaded(String day) => _loadDay(day, reload: false);

  Future<void> _loadDay(String day, {required bool reload}) {
    final current = data;
    final url = current?.archiveDayUrls[day];
    if (_disposed || current == null || url == null) {
      return Future.value();
    }
    final existing = _pending[day];
    if (existing != null) return existing;
    if (!reload && current.isDayLoaded(day) && !_failed.contains(day)) {
      return Future.value();
    }

    final generation = _generation;
    final result = Future.microtask(() => _fetchDay(day, url, generation));
    _pending[day] = result;
    _failed.remove(day);
    notifyListeners();
    return result;
  }

  Future<void> _fetchDay(String day, String url, int generation) async {
    if (_disposed || generation != _generation) return;
    try {
      final result = await api.fetchArchiveDay(day, url);
      if (_disposed || generation != _generation) return;
      _snapshot = CachedArchive(
        response: data!.withArchiveDays({day: result}),
        fetchedAt: fetchedAt,
      );
      _dirty = true;
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _failed.add(day);
    }
    _pending.remove(day);
    notifyListeners();
    await _persistIfIdle();
  }

  Future<void> ensureAllDaysLoaded() =>
      _loadDays(data?.archiveDayUrls.keys ?? const <String>[], reload: false);

  Future<void> _loadDays(Iterable<String> days, {required bool reload}) async {
    await Future.wait([
      for (final day in days) _loadDay(day, reload: reload),
    ]);
  }

  // One write for concurrent day requests. Serialize snapshots so a slower
  // previous write can never replace a newer catalog.
  Future<void> _persistIfIdle() {
    final snapshot = _snapshot;
    if (!_dirty || snapshot == null || _pending.isNotEmpty) return _writes;
    _dirty = false;
    return _writes = _writes.then((_) async {
      try {
        await storage.saveCachedArchive(
          snapshot.response,
          fetchedAt: snapshot.fetchedAt,
        );
      } catch (error) {
        debugPrint('Error saving archive cache: $error');
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _pending.clear();
    unawaited(_persistIfIdle());
    super.dispose();
  }
}
