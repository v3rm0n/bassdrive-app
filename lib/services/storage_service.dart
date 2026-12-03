import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_response.dart';
import '../models/episode.dart';
import '../models/listening_progress.dart';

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
  static const String _progressKey = 'listening_progress';
  static const String _completedKey = 'completed_episodes';
  static const String _favouritesKey = 'favourite_episodes';
  static const String _followedShowsKey = 'followed_shows';
  static const String _liveStreamTimeKey = 'live_stream_listening_time';
  static const String _archivesTimeKey = 'archives_listening_time';
  static const String _autoDownloadEnabledKey = 'auto_download_enabled';
  static const String _endOfEpisodeBehaviorKey = 'end_of_episode_behavior';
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
  Set<String> _followedShowsCache = {};
  Future<void>? _appStateWrite;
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
      _followedShowsVersion.value++;
    });
  }

  // Keep cached settings and followed shows in sync with app-state resets.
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

  Future<void> saveProgress(ListeningProgress progress) async {
    if (_prefs == null) await initialize();

    final key = '$_progressKey.${progress.episodeId}';
    await _prefs!.setString(key, jsonEncode(progress.toJson()));
    _progressVersion.value++;
  }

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

  Future<void> markEpisodeCompleted(String episodeId) async {
    if (_prefs == null) await initialize();

    final completed = _ensureCompletedCache();
    if (completed.add(episodeId)) {
      await _prefs!.setStringList(_completedKey, completed.toList());
    }

    _progressVersion.value++;
  }

  Future<List<String>> getCompletedEpisodes() async {
    if (_prefs == null) await initialize();
    return _ensureCompletedCache().toList();
  }

  Future<bool> isEpisodeCompleted(String episodeId) async {
    if (_prefs == null) await initialize();
    return _ensureCompletedCache().contains(episodeId);
  }

  Future<void> clearProgress(String episodeId) async {
    if (_prefs == null) await initialize();

    final key = '$_progressKey.$episodeId';
    await _prefs!.remove(key);
    _progressVersion.value++;
  }

  Future<void> clearAllProgress() async {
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
    _progressVersion.value++;
  }

  /// Clears ALL app state from SharedPreferences - USE WITH CAUTION
  Future<void> clearAllAppState() {
    return _queueAppStateWrite(() async {
      if (_prefs == null) await initialize();

      _favouritesCache?.clear();
      _completedCache?.clear();
      await _prefs!.clear();
      _followedShowsCache.clear();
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

  Future<void> addToFavourites(String episodeId) async {
    if (_prefs == null) await initialize();

    final favourites = _ensureFavouritesCache();
    if (favourites.add(episodeId)) {
      await _prefs!.setStringList(_favouritesKey, favourites.toList());
      _favouritesVersion.value++;
    }
  }

  Future<void> removeFromFavourites(String episodeId) async {
    if (_prefs == null) await initialize();

    final favourites = _ensureFavouritesCache();
    if (favourites.remove(episodeId)) {
      await _prefs!.setStringList(_favouritesKey, favourites.toList());
      _favouritesVersion.value++;
    }
  }

  Future<bool> isFavourite(String episodeId) async {
    if (_prefs == null) await initialize();
    return _ensureFavouritesCache().contains(episodeId);
  }

  Future<List<String>> getFavourites() async {
    if (_prefs == null) await initialize();
    return _ensureFavouritesCache().toList();
  }

  Future<Set<String>> getFavouriteIds() async {
    if (_prefs == null) await initialize();
    return Set<String>.from(_ensureFavouritesCache());
  }

  Future<void> toggleFavourite(String episodeId) async {
    if (await isFavourite(episodeId)) {
      await removeFromFavourites(episodeId);
    } else {
      await addToFavourites(episodeId);
    }
  }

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

  Future<Map<String, Duration>> getAllListeningTime() async {
    return {
      'liveStream': await getLiveStreamListeningTime(),
      'archives': await getArchivesListeningTime(),
      'total':
          await getLiveStreamListeningTime() + await getArchivesListeningTime(),
    };
  }

  Future<void> resetListeningTime() async {
    if (_prefs == null) await initialize();

    await _prefs!.remove(_liveStreamTimeKey);
    await _prefs!.remove(_archivesTimeKey);
  }
}
