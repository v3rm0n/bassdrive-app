import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';

import '../models/episode.dart';
import '../models/show_index.dart';
import 'download_service.dart';
import 'storage_service.dart';

class CarLibrary {
  CarLibrary(this.storage, this.downloads, this.index);

  final StorageService storage;
  final DownloadService downloads;
  final ShowIndex? Function() index;
  Future<void> Function(bool allDays)? prepare;

  static const live = 'live_stream';
  static const root = [
    MediaItem(id: live, title: 'Live Radio', playable: true),
    MediaItem(id: 'resume', title: 'Continue Listening', playable: false),
    MediaItem(id: 'favourites', title: 'Favourites', playable: false),
    MediaItem(id: 'downloads', title: 'Downloads', playable: false),
  ];

  Episode? _offline(DownloadedEpisode? file) {
    if (file == null) return null;
    return Episode(
        name: file.episodeName,
        show: file.showName,
        url: file.originalUrl,
        encodedUrl: file.episodeId);
  }

  Future<Episode?> resolve(String id) async {
    final known =
        index()?.episodes[id] ?? _offline(downloads.downloadedEpisodes[id]);
    if (known != null) return known;
    final last = await storage.getLastPlayedEpisode();
    if (last?.id == id) return last;
    await prepare?.call(true);
    return index()?.episodes[id];
  }

  MediaItem item(Episode episode) => MediaItem(
      id: episode.id,
      title: episode.displayName,
      artist: episode.show,
      playable: true);

  Future<List<MediaItem>> browse(String parent) async {
    if (parent == AudioService.browsableRootId) return root;
    if (parent == AudioService.recentRootId) {
      final last = await storage.getLastPlayedEpisode();
      return [last == null ? root.first : item(last)];
    }
    final files = downloads.downloadedEpisodes;
    final Iterable<String> ids = switch (parent) {
      'downloads' => files.keys,
      'resume' => (await storage.getRecentProgress())
          .where((p) => !p.isCompleted)
          .map((p) => p.episodeId),
      'favourites' => (await storage.getFavouriteIds()).toList().reversed,
      _ => const [],
    };
    final last = await storage.getLastPlayedEpisode();
    Episode? find(String id) =>
        index()?.episodes[id] ??
        _offline(files[id]) ??
        (last?.id == id ? last : null);
    final selected = ids.take(50).toList();
    if (selected.any((id) => find(id) == null)) await prepare?.call(true);
    return [
      for (final id in selected)
        if (find(id) case final episode?) item(episode)
    ];
  }
}

void connectCarPlay(AudioHandler handler) {
  const MethodChannel('io.maido.bassdrive/car')
      .setMethodCallHandler((call) async {
    final id = call.arguments as String;
    if (call.method == 'browse') {
      return [
        for (final item in await handler.getChildren(id))
          {
            'id': item.id,
            'title': item.title,
            'artist': item.artist,
            'playable': item.playable
          }
      ];
    }
    if (call.method != 'play') throw MissingPluginException();
    await handler.playFromMediaId(id);
    return handler.playbackState.value.processingState !=
        AudioProcessingState.error;
  });
}
