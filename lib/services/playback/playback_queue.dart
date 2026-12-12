import '../../models/episode.dart';
import '../storage_service.dart';

sealed class PlaybackTarget {}

class PlayEpisode extends PlaybackTarget {
  PlayEpisode(this.episode);
  final Episode episode;
}

class PlayLive extends PlaybackTarget {
  PlayLive(this.url);
  final String url;
}

class PlaybackQueue {
  final _items = <Episode>[];
  List<Episode>? _show;

  List<Episode> get items => List.unmodifiable(_items);
  bool get isNotEmpty => _items.isNotEmpty;

  void setShow(List<Episode>? episodes) {
    _show = episodes == null ? null : List.unmodifiable(episodes);
  }

  void add(Episode episode, {bool next = false}) {
    _items.removeWhere((item) => item.id == episode.id);
    _items.insert(next ? 0 : _items.length, episode);
  }

  Episode removeAt(int index) => _items.removeAt(index);

  void reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    _items.insert(newIndex, _items.removeAt(oldIndex));
  }

  void clear() => _items.clear();

  PlaybackTarget? complete(
    Episode episode, {
    required bool sleepAtEnd,
    required EndOfEpisodeBehavior behavior,
    required String? liveUrl,
    List<Episode>? indexedShow,
  }) {
    if (sleepAtEnd) return null;
    if (_items.isNotEmpty) return PlayEpisode(removeAt(0));

    if (behavior == EndOfEpisodeBehavior.nextInShow) {
      // More archive days may have arrived since playback started.
      final show = indexedShow != null &&
              indexedShow.any((item) => item.id == episode.id)
          ? indexedShow
          : _show;
      if (show == null) return null;
      final index = show.indexWhere((item) => item.id == episode.id);
      if (index >= 0 && index + 1 < show.length) {
        return PlayEpisode(show[index + 1]);
      }
    }
    if (behavior == EndOfEpisodeBehavior.handoffToLive && liveUrl != null) {
      return PlayLive(liveUrl);
    }
    return null;
  }
}
