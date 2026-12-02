import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/api_response.dart';
import '../models/listening_progress.dart';

class StorageService {
  static const String _progressKey = 'listening_progress';
  static const String _completedKey = 'completed_episodes';
  static const String _favouritesKey = 'favourite_episodes';
  static const String _liveStreamTimeKey = 'live_stream_listening_time';
  static const String _archivesTimeKey = 'archives_listening_time';
  static const String _autoDownloadEnabledKey = 'auto_download_enabled';
  static const String _archiveCacheKey = 'cached_archive_response';

  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  SharedPreferences? _prefs;
  Set<String>? _favouritesCache;
  Set<String>? _completedCache;
  final ValueNotifier<int> _favouritesVersion = ValueNotifier<int>(0);
  final ValueNotifier<bool> _autoDownloadEnabled = ValueNotifier<bool>(false);

  /// Notifies listeners whenever the saved favourites set changes.
  ValueListenable<int> get favouritesListenable => _favouritesVersion;

  bool get autoDownloadEnabled => _autoDownloadEnabled.value;
  ValueListenable<bool> get autoDownloadListenable => _autoDownloadEnabled;

  bool get isInitialized => _prefs != null;

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    _favouritesCache = (_prefs!.getStringList(_favouritesKey) ?? []).toSet();
    _completedCache = (_prefs!.getStringList(_completedKey) ?? []).toSet();
    _autoDownloadEnabled.value =
        _prefs!.getBool(_autoDownloadEnabledKey) ?? false;
  }

  Future<void> setAutoDownloadEnabled(bool enabled) async {
    if (_prefs == null) await initialize();

    await _prefs!.setBool(_autoDownloadEnabledKey, enabled);
    _autoDownloadEnabled.value =
        _prefs!.getBool(_autoDownloadEnabledKey) ?? false;
  }

  Future<void> saveCachedArchive(ApiResponse response) async {
    if (_prefs == null) await initialize();

    await _prefs!.setString(_archiveCacheKey, jsonEncode(response.toJson()));
  }

  Future<ApiResponse?> getCachedArchive() async {
    try {
      if (_prefs == null) await initialize();

      final cached = _prefs!.getString(_archiveCacheKey);
      if (cached == null) return null;

      return ApiResponse.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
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
  }

  Future<ListeningProgress?> getProgress(String episodeId) async {
    if (_prefs == null) await initialize();

    final key = '$_progressKey.$episodeId';
    final jsonString = _prefs!.getString(key);

    // Check if episode is in completed list
    final isCompleted = _ensureCompletedCache().contains(episodeId);

    if (jsonString == null) {
      // If no progress but is completed, return a completed progress
      if (isCompleted) {
        return ListeningProgress(
          episodeId: episodeId,
          episodeName: '',
          showName: '',
          position: Duration.zero,
          lastPlayed: DateTime.now(),
          isCompleted: true,
        );
      }
      return null;
    }

    try {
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
    final allKeys = _prefs!.getKeys().where(
          (key) => key.startsWith('$_progressKey.'),
        );

    for (final key in allKeys) {
      final jsonString = _prefs!.getString(key);
      if (jsonString != null) {
        try {
          final jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
          final progress = ListeningProgress.fromJson(jsonMap);
          allProgress[progress.episodeId] = progress;
        } catch (e) {
          // Skip invalid entries
        }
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

    // Also update the progress to mark it as completed
    final existingProgress = await getProgress(episodeId);
    if (existingProgress != null && !existingProgress.isCompleted) {
      await saveProgress(existingProgress.copyWith(isCompleted: true));
    }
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
  }

  /// Clears ALL app state from SharedPreferences - USE WITH CAUTION
  Future<void> clearAllAppState() async {
    if (_prefs == null) await initialize();

    _favouritesCache?.clear();
    _completedCache?.clear();
    await _prefs!.clear();
    _autoDownloadEnabled.value =
        _prefs!.getBool(_autoDownloadEnabledKey) ?? false;
    _favouritesVersion.value++;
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
