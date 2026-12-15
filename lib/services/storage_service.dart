import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_response.dart';
import '../models/episode.dart';
import '../models/listening_progress.dart';
import '../models/live_moment.dart';
import 'download_service.dart';
import 'sync/nostr_sync_codec.dart';
import 'sync/sync_record.dart';

part 'storage_sync.dart';

enum EndOfEpisodeBehavior { stop, nextInShow, handoffToLive }

class CachedArchive {
  const CachedArchive({
    required this.response,
    this.fetchedAt,
  });

  final ApiResponse response;
  final DateTime? fetchedAt;

  bool isFresh({
    DateTime? now,
    Duration ttl = StorageService.archiveCacheTtl,
  }) {
    final current = (now ?? DateTime.now()).toUtc();
    final reference = (fetchedAt ?? response.updated)?.toUtc();
    if (reference == null) return false;
    if (current.isBefore(reference)) return false;
    return current.difference(reference) < ttl;
  }
}

class StorageService {
  static const Duration archiveCacheTtl = Duration(hours: 1);
  static const String _syncKey = 'nostr_sync_v1';
  static const String _progressKey = 'listening_progress';
  static const String _completedKey = 'completed_episodes';
  static const String _favouritesKey = 'favourite_episodes';
  static const String _followedShowsKey = 'followed_shows';
  static const String _liveStreamTimeKey = 'live_stream_listening_time';
  static const String _archivesTimeKey = 'archives_listening_time';
  static const String _autoDownloadEnabledKey = 'auto_download_enabled';
  static const String _endOfEpisodeBehaviorKey = 'end_of_episode_behavior';
  static const String _artAlternatesKey = 'episode_art_alternates';
  static const String _archiveCacheKey = 'cached_archive_response';
  static const String _archiveCacheFetchedAtKey = 'cached_archive_fetched_at';
  static const String _lastPlayedEpisodeKey = 'last_played_episode';
  static const String _playbackVolumeKey = 'playback_volume';

  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  SharedPreferences? _prefs;
  Set<String>? _favouritesCache;
  Set<String>? _completedCache;
  Set<String> _artAlternates = {};
  Set<String> _followedShowsCache = {};
  Future<void>? _appStateWrite;
  StoredSyncState? _storedSyncState;
  final _syncChanges = ValueNotifier<int>(0);
  final ValueNotifier<int> _favouritesVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _followedShowsVersion = ValueNotifier<int>(0);
  final ValueNotifier<int> _progressVersion = ValueNotifier<int>(0);
  final ValueNotifier<bool> _autoDownloadEnabled = ValueNotifier<bool>(false);
  final _endOfEpisodeBehavior = ValueNotifier(EndOfEpisodeBehavior.stop);
  double _playbackVolume = 1.0;

  /// Notifies listeners whenever the saved favourites set changes.
  ValueListenable<int> get favouritesListenable => _favouritesVersion;

  ValueListenable<int> get followedShowsListenable => _followedShowsVersion;

  /// Notifies listeners when listening progress is saved, completed or cleared.
  ValueListenable<int> get progressListenable => _progressVersion;

  bool get autoDownloadEnabled => _autoDownloadEnabled.value;
  ValueListenable<bool> get autoDownloadListenable => _autoDownloadEnabled;

  EndOfEpisodeBehavior get endOfEpisodeBehavior => _endOfEpisodeBehavior.value;
  ValueListenable<EndOfEpisodeBehavior> get endOfEpisodeBehaviorListenable =>
      _endOfEpisodeBehavior;

  bool get isInitialized => _prefs != null;
  double get playbackVolume => _playbackVolume;

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    _storedSyncState = await _readSyncState();
    _artAlternates = (_prefs!.getStringList(_artAlternatesKey) ?? []).toSet();
    final savedVolume = _prefs!.get(_playbackVolumeKey);
    _playbackVolume = savedVolume is double ? savedVolume.clamp(0.0, 1.0) : 1.0;
    _favouritesCache = (_prefs!.getStringList(_favouritesKey) ?? []).toSet();
    _completedCache = (_prefs!.getStringList(_completedKey) ?? []).toSet();
    _autoDownloadEnabled.value =
        _prefs!.getBool(_autoDownloadEnabledKey) ?? false;
    final savedBehavior = _prefs!.get(_endOfEpisodeBehaviorKey);
    _endOfEpisodeBehavior.value = EndOfEpisodeBehavior.values.firstWhere(
      (behavior) => behavior.name == savedBehavior,
      orElse: () => EndOfEpisodeBehavior.stop,
    );
    final followedShows =
        (_prefs!.getStringList(_followedShowsKey) ?? []).toSet();
    if (!setEquals(_followedShowsCache, followedShows)) {
      _followedShowsCache = followedShows;
      _followedShowsVersion.value++;
    }
  }

  bool isShowFollowedSync(String showId) =>
      _followedShowsCache.contains(showId);

  Future<bool> isShowFollowed(String showId) async {
    if (_prefs == null) await initialize();
    return isShowFollowedSync(showId);
  }

  Future<Set<String>> getFollowedShowIds() async {
    if (_prefs == null) await initialize();
    return Set.of(_followedShowsCache);
  }

  Future<void> followShow(String showId) =>
      _updateFollowedShow(showId, followed: true);

  Future<void> unfollowShow(String showId) =>
      _updateFollowedShow(showId, followed: false);

  Future<void> toggleFollowShow(String showId) => _updateFollowedShow(showId);

  Future<void> _updateFollowedShow(String showId, {bool? followed}) {
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();
      final next = Set.of(_followedShowsCache);
      final shouldFollow = followed ?? !next.contains(showId);
      final changed = shouldFollow ? next.add(showId) : next.remove(showId);
      if (!changed) return;

      final saved =
          await _prefs!.setStringList(_followedShowsKey, next.toList());
      if (!saved) throw StateError('Could not save followed shows');
      _followedShowsCache = next;
      await _rememberSyncChange(
        SyncField.followedShow,
        showId,
        shouldFollow ? true : null,
      );
      _followedShowsVersion.value++;
    });
  }

  // Serialize sync imports, local mutations, and app-state resets.
  Future<void> _queueAppStateWrite(Future<void> Function() write) async {
    final previous = _appStateWrite;
    final completion = Completer<void>();
    _appStateWrite = completion.future;
    try {
      if (previous != null) await previous;
      await write();
    } finally {
      if (_appStateWrite == completion.future) _appStateWrite = null;
      completion.complete();
    }
  }

  Future<void> setAutoDownloadEnabled(bool enabled) async {
    if (_prefs == null) await initialize();

    await _prefs!.setBool(_autoDownloadEnabledKey, enabled);
    _autoDownloadEnabled.value =
        _prefs!.getBool(_autoDownloadEnabledKey) ?? false;
  }

  Future<void> setEndOfEpisodeBehavior(EndOfEpisodeBehavior behavior) {
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();

      final saved =
          await _prefs!.setString(_endOfEpisodeBehaviorKey, behavior.name);
      if (!saved) throw StateError('Could not save end-of-episode behavior');
      _endOfEpisodeBehavior.value = behavior;
    });
  }

  Future<void> setPlaybackVolume(double volume) {
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();

      final clamped = volume.clamp(0.0, 1.0);
      final saved = await _prefs!.setDouble(_playbackVolumeKey, clamped);
      if (!saved) throw StateError('Could not save playback volume');
      _playbackVolume = clamped;
    });
  }

  // Keep only the exceptions to date-based artwork for offline playback.
  bool usesAlternateArtwork(String id) => _artAlternates.contains(id);

  Future<void> cacheArtworkAlternates(Set<String> ids,
      {required bool complete}) {
    final next = complete ? ids : _artAlternates.union(ids);
    if (setEquals(_artAlternates, next)) return Future.value();
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();
      if (await _prefs!.setStringList(_artAlternatesKey, next.toList())) {
        _artAlternates = next;
      }
    });
  }

  Future<void> saveCachedArchive(
    ApiResponse response, {
    DateTime? fetchedAt,
  }) async {
    if (_prefs == null) await initialize();

    await _prefs!.setString(_archiveCacheKey, jsonEncode(response.toJson()));
    if (fetchedAt != null) {
      await _prefs!.setString(
        _archiveCacheFetchedAtKey,
        fetchedAt.toUtc().toIso8601String(),
      );
    } else {
      await _prefs!.remove(_archiveCacheFetchedAtKey);
    }
  }

  Future<CachedArchive?> getCachedArchiveEntry() async {
    try {
      if (_prefs == null) await initialize();

      final cached = _prefs!.getString(_archiveCacheKey);
      if (cached == null) return null;

      final response =
          ApiResponse.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      final rawFetchedAt = _prefs!.get(_archiveCacheFetchedAtKey);
      final fetchedAt =
          rawFetchedAt is String ? DateTime.tryParse(rawFetchedAt) : null;
      return CachedArchive(response: response, fetchedAt: fetchedAt);
    } catch (_) {
      return null;
    }
  }

  Future<ApiResponse?> getCachedArchive() async {
    return (await getCachedArchiveEntry())?.response;
  }

  Set<String> _ensureFavouritesCache() {
    return _favouritesCache ??=
        (_prefs!.getStringList(_favouritesKey) ?? []).toSet();
  }

  Set<String> _ensureCompletedCache() {
    return _completedCache ??=
        (_prefs!.getStringList(_completedKey) ?? []).toSet();
  }

  /// Synchronous check backed by the in-memory cache once initialized.
  bool isFavouriteSync(String episodeId) {
    final cache = _favouritesCache;
    if (cache == null) return false;
    return cache.contains(episodeId);
  }

  bool get hasMoments =>
      _prefs?.getStringList('live_moments')?.isNotEmpty ?? false;

  List<LiveMoment> get moments => [
        for (final value
            in _prefs?.getStringList('live_moments') ?? const <String>[])
          LiveMoment.fromJson(jsonDecode(value)),
      ];

  Future<void> saveMoment(LiveMoment moment, {bool delete = false}) =>
      _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();
        final updated = moments..removeWhere((m) => m.time == moment.time);
        if (!delete) updated.add(moment);
        updated.sort((a, b) => b.time.compareTo(a.time));
        if (!await _prefs!.setStringList('live_moments',
            updated.map((m) => jsonEncode(m.toJson())).toList())) {
          throw StateError('Could not save moment');
        }
      });

  Future<void> finishProgressWrites() => _queueAppStateWrite(() async {});

  Future<void> saveProgress(ListeningProgress progress) =>
      _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();

        final key = '$_progressKey.${progress.episodeId}';
        final value = progress.toJson();
        final state = syncState;
        // The local checkpoint doubles as a durable journal until the next
        // snapshot. Do not copy or encode the entire library on each tick.
        final record = state == null
            ? null
            : _localRecord(
                state, SyncField.progress, progress.episodeId, value);
        if (!await _prefs!.setString(
            key,
            jsonEncode({
              ...value,
              if (record != null) 'syncDevice': record.device,
              if (record != null) 'syncAt': record.changedAt,
            }))) {
          throw StateError('Could not save listening progress');
        }
        if (state != null && record != null) {
          state.records[record.key] = record;
          state.pending[record.key] = {};
        }
        _progressVersion.value++;
      });

  Future<void> saveLastPlayedEpisode(Episode episode) async {
    if (_prefs == null) await initialize();

    await _prefs!
        .setString(_lastPlayedEpisodeKey, jsonEncode(episode.toJson()));
  }

  Future<Episode?> getLastPlayedEpisode() async {
    try {
      if (_prefs == null) await initialize();

      final saved = _prefs!.getString(_lastPlayedEpisodeKey);
      if (saved == null) return null;

      return Episode.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearLastPlayedEpisode() async {
    if (_prefs == null) await initialize();

    await _prefs!.remove(_lastPlayedEpisodeKey);
  }

  Future<ListeningProgress?> getProgress(String episodeId) async {
    if (_prefs == null) await initialize();

    return getProgressSync(episodeId);
  }

  ListeningProgress? getProgressSync(String episodeId) {
    final key = '$_progressKey.$episodeId';
    final isCompleted = _ensureCompletedCache().contains(episodeId);

    try {
      final jsonString = _prefs!.getString(key);
      if (jsonString == null) {
        // An episode can be marked completed before the first progress save.
        if (!isCompleted) return null;
        return ListeningProgress(
          episodeId: episodeId,
          episodeName: '',
          showName: '',
          position: Duration.zero,
          lastPlayed: DateTime.now(),
          isCompleted: true,
        );
      }

      final jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
      final progress = ListeningProgress.fromJson(jsonMap);
      // Ensure isCompleted is synced with the completed list
      if (isCompleted && !progress.isCompleted) {
        return progress.copyWith(isCompleted: true);
      }
      return progress;
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, ListeningProgress>> getAllProgress() async {
    if (_prefs == null) await initialize();

    final allProgress = <String, ListeningProgress>{};
    final completed = _ensureCompletedCache();
    final allKeys = _prefs!.getKeys().where(
          (key) => key.startsWith('$_progressKey.'),
        );

    for (final key in allKeys) {
      try {
        final jsonString = _prefs!.getString(key);
        if (jsonString == null) continue;

        final jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
        final progress = ListeningProgress.fromJson(jsonMap);
        allProgress[progress.episodeId] = completed.contains(progress.episodeId)
            ? progress.copyWith(isCompleted: true)
            : progress;
      } catch (_) {
        // Skip invalid entries.
      }
    }

    return allProgress;
  }

  Future<List<ListeningProgress>> getRecentProgress({int limit = 20}) async {
    final allProgress = await getAllProgress();
    final sorted = allProgress.values.toList()
      ..sort((a, b) => b.lastPlayed.compareTo(a.lastPlayed));
    return sorted.take(limit).toList();
  }

  Future<void> markEpisodeCompleted(String episodeId) =>
      _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();

        final completed = _ensureCompletedCache();
        if (!completed.contains(episodeId)) {
          final updated = {...completed, episodeId};
          if (!await _prefs!.setStringList(_completedKey, updated.toList())) {
            throw StateError('Could not mark episode as played');
          }
          _completedCache = updated;
          await _rememberSyncChange(SyncField.completed, episodeId, true);
        }

        _progressVersion.value++;
      });

  /// Remove both records so an old checkpoint cannot resume near the end.
  Future<void> markEpisodeUnplayed(String episodeId) =>
      _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();
        final completed = Set.of(_ensureCompletedCache())..remove(episodeId);
        if (!await _prefs!.remove('$_progressKey.$episodeId') ||
            !await _prefs!.setStringList(_completedKey, completed.toList())) {
          throw StateError('Could not clear episode progress');
        }
        _completedCache = completed;
        await _rememberSyncChanges(episodeId, {
          SyncField.progress: null,
          SyncField.completed: null,
        });
        _progressVersion.value++;
      });

  Future<List<String>> getCompletedEpisodes() async {
    if (_prefs == null) await initialize();
    return _ensureCompletedCache().toList();
  }

  Future<bool> isEpisodeCompleted(String episodeId) async {
    if (_prefs == null) await initialize();
    return _ensureCompletedCache().contains(episodeId);
  }

  Future<void> clearProgress(String episodeId) => _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();

        final key = '$_progressKey.$episodeId';
        await _prefs!.remove(key);
        await _rememberSyncChange(SyncField.progress, episodeId, null);
        _progressVersion.value++;
      });

  Future<void> clearAllProgress() => _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();

        // Remove all progress keys
        final allKeys = _prefs!.getKeys().where(
              (key) => key.startsWith('$_progressKey.'),
            );
        for (final key in allKeys) {
          await _prefs!.remove(key);
        }
        _completedCache?.clear();
        await _prefs!.remove(_completedKey);
        await clearLastPlayedEpisode();
        await _rememberSyncChange(SyncField.progressReset, '', true);
        _progressVersion.value++;
      });

  /// Clears preferences and the sync link while keeping offline downloads.
  Future<void> clearAllAppState() {
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();

      await _deleteSyncSecret();
      _favouritesCache?.clear();
      _completedCache?.clear();
      // Never clear and restore the index. Concurrent downloads and queued
      // access-time writes retain sole ownership of it throughout the reset.
      for (final key in _prefs!.getKeys()) {
        if (key != DownloadService.indexKey) await _prefs!.remove(key);
      }
      _storedSyncState = null;
      _syncChanges.value++;
      _followedShowsCache.clear();
      _artAlternates.clear();
      _autoDownloadEnabled.value =
          _prefs!.getBool(_autoDownloadEnabledKey) ?? false;
      _endOfEpisodeBehavior.value = EndOfEpisodeBehavior.stop;
      _playbackVolume = 1.0;
      _favouritesVersion.value++;
      _progressVersion.value++;
      _followedShowsVersion.value++;
    });
  }

  // ==================== FAVOURITES ====================

  Future<void> addToFavourites(String episodeId) =>
      _updateFavourite(episodeId, favourite: true);

  Future<void> removeFromFavourites(String episodeId) =>
      _updateFavourite(episodeId, favourite: false);

  Future<void> _updateFavourite(String episodeId, {bool? favourite}) {
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();
      final favourites = Set.of(_ensureFavouritesCache());
      final shouldSave = favourite ?? !favourites.contains(episodeId);
      final changed =
          shouldSave ? favourites.add(episodeId) : favourites.remove(episodeId);
      if (!changed) return;
      if (!await _prefs!.setStringList(_favouritesKey, favourites.toList())) {
        throw StateError('Could not save favourites');
      }
      _favouritesCache = favourites;
      await _rememberSyncChange(
        SyncField.favourite,
        episodeId,
        shouldSave ? true : null,
      );
      _favouritesVersion.value++;
    });
  }

  Future<bool> isFavourite(String episodeId) async {
    if (_prefs == null) await initialize();
    return _ensureFavouritesCache().contains(episodeId);
  }

  Future<Set<String>> getFavouriteIds() async {
    if (_prefs == null) await initialize();
    return Set<String>.from(_ensureFavouritesCache());
  }

  Future<void> toggleFavourite(String episodeId) => _updateFavourite(episodeId);

  // ==================== LISTENING TIME TRACKING ====================

  Future<void> addLiveStreamListeningTime(Duration duration) async {
    if (_prefs == null) await initialize();

    final currentTime = await getLiveStreamListeningTime();
    final newTime = currentTime + duration;
    await _prefs!.setInt(_liveStreamTimeKey, newTime.inSeconds);
  }

  Future<Duration> getLiveStreamListeningTime() async {
    if (_prefs == null) await initialize();

    final seconds = _prefs!.getInt(_liveStreamTimeKey) ?? 0;
    return Duration(seconds: seconds);
  }

  Future<void> addArchivesListeningTime(Duration duration) async {
    if (_prefs == null) await initialize();

    final currentTime = await getArchivesListeningTime();
    final newTime = currentTime + duration;
    await _prefs!.setInt(_archivesTimeKey, newTime.inSeconds);
  }

  Future<Duration> getArchivesListeningTime() async {
    if (_prefs == null) await initialize();

    final seconds = _prefs!.getInt(_archivesTimeKey) ?? 0;
    return Duration(seconds: seconds);
  }

  Future<void> resetListeningTime() async {
    if (_prefs == null) await initialize();

    await _prefs!.remove(_liveStreamTimeKey);
    await _prefs!.remove(_archivesTimeKey);
  }
}
