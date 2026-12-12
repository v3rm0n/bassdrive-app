import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/services/download_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _downloadsKey = 'downloaded_episodes';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory directory;
  late DownloadService service;
  late _DownloadAdapter adapter;
  late DateTime now;
  final episode = Episode(
    name: 'New',
    show: 'Show',
    url: 'https://example.com/new.mp3',
    encodedUrl: 'https://example.com/new.mp3',
  );

  DownloadedEpisode cached(
    String id, {
    DownloadType type = DownloadType.auto,
    int bytes = 10,
    int downloadedDaysAgo = 5,
    int accessedDaysAgo = 3,
  }) {
    return DownloadedEpisode(
      episodeId: id,
      episodeName: id,
      showName: 'Show',
      originalUrl: 'https://example.com/$id.mp3',
      localPath: '${directory.path}/$id.mp3',
      downloadedAt: now.subtract(Duration(days: downloadedDaysAgo)),
      lastAccessedAt: now.subtract(Duration(days: accessedDaysAgo)),
      fileSize: bytes,
      type: type,
    );
  }

  Future<void> seed(List<DownloadedEpisode> episodes) async {
    for (final episode in episodes) {
      // Quota checks use saved sizes, so a small file can stand in for 2 GB.
      await File(episode.localPath).writeAsBytes([1]);
    }
    SharedPreferences.setMockInitialValues({
      _downloadsKey: jsonEncode(episodes.map((e) => e.toJson()).toList()),
    });
    await service.initialize();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('bassdrive_downloads_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (call) async => directory.path,
    );
    adapter = _DownloadAdapter();
    service = DownloadService.withClient(Dio()..httpClientAdapter = adapter);
    now = DateTime.now();
  });

  tearDown(() async {
    await service.deleteAllDownloads();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(pathProvider, null);
    await directory.delete(recursive: true);
  });

  for (final accessBeforeRestart in [false, true]) {
    test('reset retains downloads with local access=$accessBeforeRestart',
        () async {
      final auto = cached('auto');
      final manual = cached('manual', type: DownloadType.manual);
      await seed([auto, manual]);
      final storage = StorageService();
      await storage.initialize();
      await storage.clearAllAppState();
      if (accessBeforeRestart) {
        expect(await service.getLocalPath('auto'), auto.localPath);
        await service.evictAutoDownloadsForSpace();
      }
      await (await SharedPreferences.getInstance()).reload();
      service = DownloadService.withClient(Dio()..httpClientAdapter = adapter);
      await service.initialize();
      expect(service.totalDownloadedBytes, 20);
      expect(service.downloadedEpisodes['auto']?.type, DownloadType.auto);
      expect(service.downloadedEpisodes['manual']?.type, DownloadType.manual);
      expect(await service.getLocalPath('manual'), manual.localPath);
      expect(adapter.requests, 0);
      expect(await service.deleteAllDownloads(), 0);
      expect(await File(manual.localPath).exists(), isFalse);
      expect(await File(auto.localPath).exists(), isFalse);
    });
  }

  test('reset during transfer and queued access retains both files', () async {
    await seed([cached('old')]);
    await StorageService().initialize();
    adapter.release = Completer<void>();
    final transfer = service.downloadEpisode(episode);
    await adapter.started.future;
    await service.getLocalPath('old');
    final reset = StorageService().clearAllAppState();
    adapter.release!.complete();
    await Future.wait([transfer, reset]);
    await service.initialize();
    expect(
        service.downloadedEpisodes.keys, unorderedEquals(['old', episode.id]));
  });

  test('delete all reports and keeps files that failed deletion', () async {
    final retained = cached('retained');
    service = DownloadService.withClient(Dio(), deleteFile: (path) async {
      if (path == retained.localPath) throw const FileSystemException();
      await File(path).delete();
    });
    await seed([retained, cached('removed')]);
    expect(await service.deleteAllDownloads(), 1);
    await service.initialize();
    expect(service.downloadedEpisodes.keys, ['retained']);
    expect(service.totalDownloadedBytes, retained.fileSize);
  });

  for (final type in DownloadType.values) {
    for (final scheme in ['http', 'https']) {
      test('$type requests HTTPS and retains $scheme identity on restart',
          () async {
        const path = 'archives.bassdrivearchive.com/Mix%20A%2FB.mp3';
        final id = '$scheme://$path';
        final mix = Episode(name: 'Mix', show: 'Show', url: id, encodedUrl: id);
        await seed([]);
        final storage = StorageService();
        await storage.initialize();
        await storage.addToFavourites(id);
        await storage.saveProgress(ListeningProgress(
          episodeId: id,
          episodeName: mix.name,
          showName: mix.show,
          position: const Duration(minutes: 8),
          lastPlayed: DateTime.now(),
        ));
        await service.downloadEpisode(mix, type: type);
        expect(adapter.urls, ['https://$path']);
        await service.initialize();
        await storage.initialize();
        expect(storage.isFavouriteSync(mix.id), isTrue);
        expect((await storage.getProgress(mix.id))?.position,
            const Duration(minutes: 8));
        expect(service.downloadedEpisodes[id]?.originalUrl, id);
        expect(await service.getLocalPath(id), isNotNull);
        await service.downloadEpisode(mix, type: type);
        expect(adapter.requests, 1);
      });
    }
  }

  test('round-trips download metadata and defaults legacy entries to manual',
      () {
    final original = cached('mix');
    final json = original.toJson();
    expect(json['type'], 'auto');
    expect(json['lastAccessedAt'], original.lastAccessedAt.toIso8601String());
    expect(DownloadedEpisode.fromJson(json).toJson(), json);

    json.remove('type');
    json.remove('lastAccessedAt');
    final legacy = DownloadedEpisode.fromJson(json);
    expect(legacy.type, DownloadType.manual);
    expect(legacy.lastAccessedAt, legacy.downloadedAt);
    expect(legacy.toJson()['type'], 'manual');
  });

  test('evicts the oldest accessed auto downloads and protects manual files',
      () async {
    final manual =
        cached('manual', type: DownloadType.manual, accessedDaysAgo: 9);
    final oldest = cached('oldest', downloadedDaysAgo: 4, accessedDaysAgo: 4);
    final newer = cached('newer', downloadedDaysAgo: 9, accessedDaysAgo: 1);
    await seed([manual, newer, oldest]);

    await service.evictAutoDownloadsForSpace(bytesNeeded: 5, maxBytes: 25);
    expect(
        service.downloadedEpisodes.keys, unorderedEquals(['manual', 'newer']));
    expect(await File(oldest.localPath).exists(), isFalse);

    await service.evictAutoDownloadsForSpace(maxBytes: 0);
    expect(service.downloadedEpisodes.keys, ['manual']);
    expect(await File(manual.localPath).exists(), isTrue);
    expect(await File(newer.localPath).exists(), isFalse);
  });

  test('reading a local file refreshes and persists its eviction priority',
      () async {
    final oldest = cached('oldest', accessedDaysAgo: 4);
    final newer = cached('newer', accessedDaysAgo: 1);
    await seed([oldest, newer]);

    expect(await service.getLocalPath(oldest.episodeId), oldest.localPath);
    // Queue a no-op eviction to let the background metadata write finish.
    await service.evictAutoDownloadsForSpace();

    final prefs = await SharedPreferences.getInstance();
    final saved = (jsonDecode(prefs.getString(_downloadsKey)!) as List)
        .map((item) => DownloadedEpisode.fromJson(item as Map<String, dynamic>))
        .firstWhere((episode) => episode.episodeId == oldest.episodeId);
    expect(saved.lastAccessedAt.isAfter(newer.lastAccessedAt), isTrue);
    await service.evictAutoDownloadsForSpace(maxBytes: 10);
    expect(service.downloadedEpisodes.keys, [oldest.episodeId]);
  });

  test('startup expires only old auto downloads', () async {
    final oldAuto = cached('old-auto', downloadedDaysAgo: 31);
    final oldManual = cached(
      'old-manual',
      type: DownloadType.manual,
      downloadedDaysAgo: 31,
    );
    final recent = cached('recent');
    await seed([oldAuto, oldManual, recent]);

    expect(service.downloadedEpisodes.keys,
        unorderedEquals(['old-manual', 'recent']));
    expect(await File(oldAuto.localPath).exists(), isFalse);
    await service.cleanupOldDownloads(includeManual: true);
    expect(service.downloadedEpisodes.keys, [recent.episodeId]);
  });

  test('a manual download request promotes an existing auto download',
      () async {
    final automatic = cached('automatic');
    await seed([automatic]);
    final episode = Episode(
      name: automatic.episodeName,
      show: automatic.showName,
      url: automatic.originalUrl,
      encodedUrl: automatic.episodeId,
    );
    var notifications = 0;
    void listener() => notifications++;
    service.addListener(listener);
    addTearDown(() => service.removeListener(listener));

    expect(service.getManualDownloadStatus(episode.id),
        DownloadStatus.notDownloaded);
    await service.downloadEpisode(episode);

    expect(
        service.getManualDownloadStatus(episode.id), DownloadStatus.downloaded);
    final promoted = service.downloadedEpisodes[automatic.episodeId]!;
    expect(promoted.type, DownloadType.manual);
    expect(promoted.downloadedAt, automatic.downloadedAt);
    expect(promoted.lastAccessedAt.isAfter(automatic.lastAccessedAt), isTrue);
    expect(promoted.localPath, automatic.localPath);
    expect(notifications, 1);
    await service.initialize();
    await service.evictAutoDownloadsForSpace(maxBytes: 0);
    expect(service.downloadedEpisodes[episode.id]?.type, DownloadType.manual);
  });

  test('evicts at quota before starting and rejects when manual files fill it',
      () async {
    final manual = cached('manual',
        type: DownloadType.manual, bytes: DownloadService.maxStorageBytes);
    final automatic = cached('automatic');
    await seed([manual, automatic]);

    await service.downloadEpisode(episode);

    expect(service.getDownloadStatus(episode.id), DownloadStatus.error);
    expect(adapter.requests, 0);
    expect(
        service.downloadProgress[episode.id]?.error, contains('Storage limit'));
    expect(service.downloadedEpisodes.keys, ['manual']);
    expect(await File(automatic.localPath).exists(), isFalse);
    expect(await File(manual.localPath).exists(), isTrue);
  });

  test('starts at quota if an auto download can make room', () async {
    final manual = cached('manual',
        type: DownloadType.manual, bytes: DownloadService.maxStorageBytes - 10);
    final automatic = cached('automatic');
    await seed([manual, automatic]);

    await service.downloadEpisode(episode);

    expect(service.getDownloadStatus(episode.id), DownloadStatus.downloaded);
    expect(service.downloadedEpisodes.keys,
        unorderedEquals(['manual', episode.id]));
    expect(await File(automatic.localPath).exists(), isFalse);
  });

  test('completion evicts older auto files and protects the new download',
      () async {
    final manual = cached('manual',
        type: DownloadType.manual, bytes: DownloadService.maxStorageBytes - 3);
    final automatic = cached('automatic', bytes: 2);
    await seed([manual, automatic]);

    await service.downloadEpisode(episode, type: DownloadType.auto);

    expect(service.getDownloadStatus(episode.id), DownloadStatus.downloaded);
    expect(service.downloadedEpisodes.keys,
        unorderedEquals(['manual', episode.id]));
    expect(service.downloadedEpisodes[episode.id]?.type, DownloadType.auto);
    expect(await File(automatic.localPath).exists(), isFalse);
    expect(service.totalDownloadedBytes, DownloadService.maxStorageBytes + 1);
  });
}

class _DownloadAdapter implements HttpClientAdapter {
  final urls = <String>[];
  int get requests => urls.length;
  final started = Completer<void>();
  Completer<void>? release;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    urls.add(options.uri.toString());
    if (!started.isCompleted) started.complete();
    await release?.future;
    return ResponseBody.fromBytes([1, 2, 3, 4], 200,
        headers: {
          Headers.contentLengthHeader: ['4'],
        });
  }

  @override
  void close({bool force = false}) {}
}
