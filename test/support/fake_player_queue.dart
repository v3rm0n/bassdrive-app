import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:flutter/foundation.dart';

mixin FakePlayerQueue on ChangeNotifier implements AudioPlayerService {
  final _queue = <Episode>[];
  String? registeredLiveStreamUrl;

  @override
  void setLiveStreamUrl(String? url) => registeredLiveStreamUrl = url;

  @override
  List<Episode> get queue => List.unmodifiable(_queue);

  @override
  bool get hasQueue => _queue.isNotEmpty;

  @override
  void addToQueue(Episode episode) {
    _queue.removeWhere((item) => item.id == episode.id);
    _queue.add(episode);
    notifyListeners();
  }

  @override
  void playNext(Episode episode) {
    _queue.removeWhere((item) => item.id == episode.id);
    _queue.insert(0, episode);
    notifyListeners();
  }

  @override
  void removeFromQueueAt(int index) {
    _queue.removeAt(index);
    notifyListeners();
  }

  @override
  void reorderQueue(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    _queue.insert(newIndex, _queue.removeAt(oldIndex));
    notifyListeners();
  }

  @override
  void clearQueue() {
    _queue.clear();
    notifyListeners();
  }

  @override
  Future<void> playQueuedAt(int index) => playEpisode(_queue.removeAt(index));
}
