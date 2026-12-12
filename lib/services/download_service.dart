import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/episode.dart';
import 'local_file_store.dart';

class DownloadedEpisode {
  final String episodeId;
  final String episodeName;
  final String showName;
  final String originalUrl;
  final String localPath;
  final DateTime downloadedAt;
  final DateTime lastAccessedAt;
  final int fileSize;
  final DownloadType type;

  DownloadedEpisode({
    required this.episodeId,
    required this.episodeName,
    required this.showName,
    required this.originalUrl,
    required this.localPath,
    required this.downloadedAt,
    required this.fileSize,
    this.type = DownloadType.manual,
    DateTime? lastAccessedAt,
  }) : lastAccessedAt = lastAccessedAt ?? downloadedAt;

  factory DownloadedEpisode.fromJson(Map<String, dynamic> json) {
    final lastAccessedAt = json['lastAccessedAt'] as String?;
    return DownloadedEpisode(
      episodeId: json['episodeId'] as String,
      episodeName: json['episodeName'] as String,
      showName: json['showName'] as String,
      originalUrl: json['originalUrl'] as String,
      localPath: json['localPath'] as String,
      downloadedAt: DateTime.parse(json['downloadedAt'] as String),
      fileSize: json['fileSize'] as int,
      type: json['type'] == DownloadType.auto.name
          ? DownloadType.auto
          : DownloadType.manual,
      lastAccessedAt:
          lastAccessedAt == null ? null : DateTime.parse(lastAccessedAt),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'episodeId': episodeId,
      'episodeName': episodeName,
      'showName': showName,
      'originalUrl': originalUrl,
      'localPath': localPath,
      'downloadedAt': downloadedAt.toIso8601String(),
      'lastAccessedAt': lastAccessedAt.toIso8601String(),
      'fileSize': fileSize,
      'type': type.name,
    };
  }

  DownloadedEpisode copyWith({DownloadType? type, DateTime? lastAccessedAt}) {
    return DownloadedEpisode(
      episodeId: episodeId,
      episodeName: episodeName,
      showName: showName,
      originalUrl: originalUrl,
      localPath: localPath,
      downloadedAt: downloadedAt,
      fileSize: fileSize,
      type: type ?? this.type,
      lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
    );
  }

  String get formattedFileSize {
    if (fileSize < 1024) {
      return '$fileSize B';
    }
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

enum DownloadStatus { notDownloaded, downloading, downloaded, error }

enum DownloadType { manual, auto }

class DownloadProgress {
  final String episodeId;
  final DownloadStatus status;
  final double progress; // 0.0 to 1.0
  final String? error;
  final DownloadType type;

  DownloadProgress({
    required this.episodeId,
    required this.status,
    this.progress = 0.0,
    this.error,
    this.type = DownloadType.manual,
  });
}

class DownloadService extends ChangeNotifier {
  static const String indexKey = 'downloaded_episodes';
  static const int maxStorageBytes = 2 * 1024 * 1024 * 1024;

  static final DownloadService _instance = DownloadService._internal(Dio());
  factory DownloadService() => _instance;
  DownloadService._internal(
    this._dio, [
    this._deleteFile = LocalFileStore.deleteFile,
  ]);

  final Future<void> Function(String) _deleteFile;

  @visibleForTesting
  factory DownloadService.withClient(
    Dio dio, {
    Future<void> Function(String) deleteFile = LocalFileStore.deleteFile,
  }) =>
      DownloadService._internal(dio, deleteFile);

  static bool get isSupported => LocalFileStore.isSupported;

  final Dio _dio;
  SharedPreferences? _prefs;
  String? _downloadsDirPath;

  final Map<String, DownloadProgress> _downloadProgress = {};
  final Map<String, DownloadedEpisode> _downloadedEpisodes = {};
  final Map<String, ({CancelToken token, DownloadType type})> _activeDownloads =
      {};
  Future<void> _indexOperations = Future.value();

  // Keep file removal, promotion and metadata writes ordered across downloads.
  Future<T> _withIndex<T>(Future<T> Function() action) {
    final operation = _indexOperations.then((_) => action());
    _indexOperations = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  Map<String, DownloadProgress> get downloadProgress =>
      Map.unmodifiable(_downloadProgress);
  Map<String, DownloadedEpisode> get downloadedEpisodes =>
      Map.unmodifiable(_downloadedEpisodes);

  int get totalDownloadedBytes =>
      _downloadedEpisodes.values.fold(0, (sum, e) => sum + e.fileSize);
  int get downloadedCount => _downloadedEpisodes.length;

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    if (!isSupported) return;
    await _withIndex(() async {
      _downloadsDirPath = await LocalFileStore.getDownloadsDirPath();
      await _loadDownloadedEpisodes();
    });
    try {
      await cleanupOldDownloads();
    } catch (e) {
      debugPrint('Error cleaning up old downloads: $e');
    }
  }

  Future<void> _loadDownloadedEpisodes() async {
    _downloadedEpisodes.clear();
    final jsonString = _prefs!.getString(indexKey);
    if (jsonString != null) {
      try {
        final List<dynamic> jsonList = jsonDecode(jsonString);
        for (final item in jsonList) {
          final episode =
              DownloadedEpisode.fromJson(item as Map<String, dynamic>);
          // Verify file still exists
          if (await LocalFileStore.fileExists(episode.localPath)) {
            _downloadedEpisodes[episode.episodeId] = episode;
          }
        }
      } catch (e) {
        debugPrint('Error loading downloaded episodes: $e');
      }
    }
    notifyListeners();
  }

  Future<void> _saveDownloadedEpisodes() async {
    final jsonList = _downloadedEpisodes.values.map((e) => e.toJson()).toList();
    await _prefs?.setString(indexKey, jsonEncode(jsonList));
  }

  Future<String?> getLocalPath(String episodeId) async {
    if (!isSupported) return null;
    return _withIndex(() async {
      final episode = _downloadedEpisodes[episodeId];
      if (episode == null) return null;

      if (await LocalFileStore.fileExists(episode.localPath)) {
        _downloadedEpisodes[episodeId] =
            episode.copyWith(lastAccessedAt: DateTime.now());
        unawaited(_withIndex(_saveDownloadedEpisodes).catchError((Object e) {
          debugPrint('Error saving download access time: $e');
        }));
        return episode.localPath;
      }
      // File was deleted, remove from tracking
      _downloadedEpisodes.remove(episodeId);
      _downloadProgress.remove(episodeId);
      await _saveDownloadedEpisodes();
      notifyListeners();
      return null;
    });
  }

  Future<void> downloadEpisode(Episode episode,
      {DownloadType type = DownloadType.manual}) async {
    if (!isSupported || _downloadsDirPath == null) {
      return;
    }

    final episodeId = episode.id;
    final cancelToken = CancelToken();
    if (_activeDownloads.containsKey(episodeId)) return;
    _activeDownloads[episodeId] = (token: cancelToken, type: type);
    final fileName =
        '${episodeId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.mp3';
    final localPath = '$_downloadsDirPath/$fileName';
    var started = false;

    try {
      started = await _withIndex(() async {
        if (cancelToken.isCancelled) throw cancelToken.cancelError!;
        final existing = _downloadedEpisodes[episodeId];
        if (existing != null) {
          if (existing.type == DownloadType.auto &&
              type == DownloadType.manual) {
            _downloadedEpisodes[episodeId] = existing.copyWith(
              type: DownloadType.manual,
              lastAccessedAt: DateTime.now(),
            );
            _downloadProgress[episodeId] = DownloadProgress(
              episodeId: episodeId,
              status: DownloadStatus.downloaded,
              progress: 1.0,
            );
            await _saveDownloadedEpisodes();
            notifyListeners();
          }
          return false;
        }

        _downloadProgress[episodeId] = DownloadProgress(
          episodeId: episodeId,
          status: DownloadStatus.downloading,
          type: type,
        );
        notifyListeners();

        // A new download needs at least one free byte to start.
        if (await _evictAutoDownloads(
            bytesNeeded: 1, maxBytes: maxStorageBytes)) {
          await _saveDownloadedEpisodes();
          notifyListeners();
        }
        if (cancelToken.isCancelled) throw cancelToken.cancelError!;
        if (totalDownloadedBytes < maxStorageBytes) return true;

        _downloadProgress[episodeId] = DownloadProgress(
          episodeId: episodeId,
          status: DownloadStatus.error,
          error: storageLimitMessage,
          type: type,
        );
        notifyListeners();
        return false;
      });
      if (!started) return;

      await _dio.download(
        episode.streamUrl,
        localPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            _downloadProgress[episode.id] = DownloadProgress(
              episodeId: episode.id,
              status: DownloadStatus.downloading,
              progress: received / total,
              type: type,
            );
            notifyListeners();
          }
        },
      );

      final fileSize = await LocalFileStore.fileLength(localPath);

      final downloadedEpisode = DownloadedEpisode(
        episodeId: episode.id,
        episodeName: episode.displayName,
        showName: episode.show,
        originalUrl: episode.encodedUrl,
        localPath: localPath,
        downloadedAt: DateTime.now(),
        fileSize: fileSize,
        type: type,
      );

      await _withIndex(() async {
        if (cancelToken.isCancelled) throw cancelToken.cancelError!;
        _activeDownloads.remove(episodeId);
        _downloadedEpisodes[episodeId] = downloadedEpisode;
        _downloadProgress[episodeId] = DownloadProgress(
          episodeId: episodeId,
          status: DownloadStatus.downloaded,
          progress: 1.0,
          type: type,
        );
        await _evictAutoDownloads(
          maxBytes: maxStorageBytes,
          protectedEpisodeId: episodeId,
        );
        await _saveDownloadedEpisodes();
        notifyListeners();
      });
    } catch (e) {
      if (started && _activeDownloads[episodeId]?.token != cancelToken) {
        debugPrint('Error saving completed download: $e');
        notifyListeners();
        return;
      }

      if (started) {
        try {
          await LocalFileStore.deleteFile(localPath);
        } catch (error) {
          debugPrint('Error deleting partial download: $error');
        }
      }

      if (e is DioException && CancelToken.isCancel(e)) {
        // Download was cancelled, don't show error
        _downloadProgress.remove(episode.id);
        notifyListeners();
        return;
      }

      _downloadProgress[episode.id] = DownloadProgress(
        episodeId: episode.id,
        status: DownloadStatus.error,
        error: e.toString(),
        type: type,
      );
      notifyListeners();
    } finally {
      if (_activeDownloads[episodeId]?.token == cancelToken) {
        _activeDownloads.remove(episodeId);
      }
    }
  }

  /// Cancel auto-downloads when a new episode starts playing
  void cancelAutoDownloads() {
    for (final download in _activeDownloads.values) {
      if (download.type == DownloadType.auto && !download.token.isCancelled) {
        download.token.cancel('New episode started playing');
      }
    }
  }

  Future<void> deleteDownload(String episodeId) async {
    // Cancel any ongoing download first
    final cancelToken = _activeDownloads[episodeId]?.token;
    if (cancelToken != null && !cancelToken.isCancelled) {
      cancelToken.cancel('Download deleted by user');
    }

    await _withIndex(() async {
      final episode = _downloadedEpisodes[episodeId];
      if (episode != null && await _removeDownload(episode)) {
        await _saveDownloadedEpisodes();
        notifyListeners();
      }
    });
  }

  Future<int> deleteAllDownloads() async {
    // Cancel all ongoing downloads
    for (final download in _activeDownloads.values) {
      if (!download.token.isCancelled) {
        download.token.cancel('All downloads deleted');
      }
    }
    return _withIndex(() async {
      for (final episode in _downloadedEpisodes.values.toList()) {
        await _removeDownload(episode);
      }
      _downloadProgress.clear();
      await _saveDownloadedEpisodes();
      notifyListeners();
      return _downloadedEpisodes.length;
    });
  }

  Future<bool> _removeDownload(DownloadedEpisode episode) async {
    try {
      await _deleteFile(episode.localPath);
    } catch (e) {
      debugPrint('Error deleting file: $e');
      return false;
    }

    _downloadedEpisodes.remove(episode.episodeId);
    _downloadProgress.remove(episode.episodeId);
    return true;
  }

  static const storageLimitMessage =
      'Storage limit reached. Please delete some episodes.';

  // An evictable file can be promoted to a manual download without fetching it.
  DownloadStatus getManualDownloadStatus(String episodeId) =>
      _downloadedEpisodes[episodeId]?.type == DownloadType.auto
          ? DownloadStatus.notDownloaded
          : getDownloadStatus(episodeId);

  DownloadStatus getDownloadStatus(String episodeId) {
    if (_downloadedEpisodes.containsKey(episodeId)) {
      return DownloadStatus.downloaded;
    }
    return _downloadProgress[episodeId]?.status ?? DownloadStatus.notDownloaded;
  }

  double getDownloadProgress(String episodeId) {
    return _downloadProgress[episodeId]?.progress ?? 0.0;
  }

  Future<void> evictAutoDownloadsForSpace({
    int bytesNeeded = 0,
    int maxBytes = maxStorageBytes,
  }) {
    return _withIndex(() async {
      if (await _evictAutoDownloads(
          bytesNeeded: bytesNeeded, maxBytes: maxBytes)) {
        await _saveDownloadedEpisodes();
        notifyListeners();
      }
    });
  }

  Future<bool> _evictAutoDownloads({
    int bytesNeeded = 0,
    required int maxBytes,
    String? protectedEpisodeId,
  }) async {
    var usedBytes = totalDownloadedBytes;
    if (usedBytes + bytesNeeded <= maxBytes) return false;

    final candidates = _downloadedEpisodes.values
        .where((episode) =>
            episode.type == DownloadType.auto &&
            episode.episodeId != protectedEpisodeId)
        .toList()
      ..sort((a, b) => a.lastAccessedAt.compareTo(b.lastAccessedAt));

    var removed = false;
    for (final episode in candidates) {
      if (usedBytes + bytesNeeded <= maxBytes) break;
      if (await _removeDownload(episode)) {
        usedBytes -= episode.fileSize;
        removed = true;
      }
    }
    return removed;
  }

  Future<void> cleanupOldDownloads({
    int maxAgeDays = 30,
    bool includeManual = false,
  }) {
    return _withIndex(() async {
      final cutoff = DateTime.now().subtract(Duration(days: maxAgeDays));
      final expired = _downloadedEpisodes.values
          .where((episode) =>
              (includeManual || episode.type == DownloadType.auto) &&
              episode.downloadedAt.isBefore(cutoff))
          .toList();
      var removed = false;
      for (final episode in expired) {
        if (await _removeDownload(episode)) removed = true;
      }
      if (removed) {
        await _saveDownloadedEpisodes();
        notifyListeners();
      }
    });
  }
}
