import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/show_index.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:flutter/foundation.dart';

mixin FakePlayerQueue on ChangeNotifier implements AudioPlayerService {
  @override
  ShowIndex? showIndex;
  @override
  bool get isEpisodeRestored => false;
  final _queue = <Episode>[];
  String? registeredLiveStreamUrl;
  @override
  double volume = 1.0;
  @override
  bool isMuted = false;
  @override
  double get effectiveVolume => isMuted ? 0.0 : volume;

  @override
  Future<void> setVolume(double value) => _setVolume(value, unmute: true);

  @override
  Future<void> adjustVolume(double delta) =>
      _setVolume(volume + delta, unmute: delta > 0);

  Future<void> _setVolume(double value, {required bool unmute}) async {
    volume = value.clamp(0.0, 1.0);
    if (unmute && volume > 0) isMuted = false;
    notifyListeners();
  }

  @override
  Future<void> toggleMute() async {
    isMuted = !isMuted;
    notifyListeners();
  }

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
