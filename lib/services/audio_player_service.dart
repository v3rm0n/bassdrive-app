import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' hide PlayerState;
import '../models/episode.dart';
import '../models/listening_progress.dart';
import '../models/show_index.dart';
import '../services/storage_service.dart';
import '../services/download_service.dart';
import '../services/local_file_store.dart';
import 'car_library.dart';
import 'playback/listening_time_tracker.dart';
import 'playback/playback_queue.dart';
import 'playback/sleep_timer.dart';

enum PlayerState { idle, loading, playing, paused, buffering, error }

class AudioPlayerService extends ChangeNotifier {
  final AudioPlayer _player;
  late final _PlayerMediaHandler _mediaHandler = _PlayerMediaHandler(this);
  final StorageService _storageService = StorageService();
  final DownloadService _downloadService;
  final DateTime Function() _now;
  final bool _isWeb;
  int _request = 0;
  bool _changingSource = false;
  bool _playOnSourceLoad = true;
  final _subscriptions = <StreamSubscription<dynamic>>[];

  PlayerState _state = PlayerState.idle;
  Episode? _currentEpisode;
  ShowIndex? showIndex;
  final _queue = PlaybackQueue();

  // Keep the advertised stream separate from the URL of an active session.
  String? _liveStreamUrl;
  String? _activeLiveStreamUrl;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isLive = false;
  bool _liveActive = false;
  bool _liveNeedsReconnect = false;
  bool _isReconnecting = false;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  final List<Duration> _liveReconnectDelays;
  static const _defaultLiveReconnectDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
  ];
  String? _icyNowPlaying;
  String? _fallbackNowPlaying;
  bool _isEpisodeRestored = false;
  String? _error;
  late double _volume;
  bool _isMuted = false;

  late final _sleep = SleepTimer(
    now: _now,
    applyVolume: _applyVolume,
    pause: _pauseForSleepTimer,
    onChanged: notifyListeners,
  );

  // Artwork cache for iOS lock screen
  Uri? _artworkUri;
  bool _artworkPrepared = false;

  late final _listening = ListeningTimeTracker(
    now: _now,
    save: (live, elapsed) => live
        ? _storageService.addLiveStreamListeningTime(elapsed)
        : _storageService.addArchivesListeningTime(elapsed),
  );

  // just_audio_web transitions to ProcessingState.buffering on HTML5 `stalled`
  // / `waiting` and only clears it on `canplaythrough` (which iOS Safari often
  // never re-emits for long progressive MP3s), freezing just_audio's own
  // position extrapolation while audio keeps playing.
  Timer? _webPositionTimer;
  Duration _webPositionAnchor = Duration.zero;
  DateTime? _webPositionAnchorTime;
  static const _webPositionTick = Duration(milliseconds: 500);

  AudioPlayerService({
    AudioPlayer? player,
    DownloadService? downloads,
    DateTime Function()? now,
    List<Duration>? liveReconnectDelays,
    @visibleForTesting bool isWeb = kIsWeb,
  })  : _player = player ?? AudioPlayer(),
        _downloadService = downloads ?? DownloadService(),
        _now = now ?? DateTime.now,
        _isWeb = isWeb,
        _liveReconnectDelays = liveReconnectDelays == null
            ? _defaultLiveReconnectDelays
            : List.unmodifiable(liveReconnectDelays) {
    _volume = _storageService.playbackVolume.clamp(0.0, 1.0);
    _initializePlayer();
    unawaited(_applyVolume());
  }

  // Prepare artwork for iOS lock screen by copying asset to temp file
  Future<void> _prepareArtwork() async {
    if (_artworkPrepared) return;
    if (!LocalFileStore.isSupported) {
      _artworkPrepared = true;
      return;
    }

    try {
      final byteData = await rootBundle.load('assets/icon/icon.png');
      final bytes = Uint8List.sublistView(byteData);
      _artworkUri = await LocalFileStore.writeTempAssetFile(
        'bassdrive_artwork_${sha256.convert(bytes)}.png',
        bytes,
      );
      _artworkPrepared = true;
    } catch (e) {
      debugPrint('Failed to prepare artwork: $e');
    }
  }

  static String normalizeStreamUrl(String url) =>
      Episode.normalizeStreamUrl(url);

  void _initializePlayer() {
    _subscriptions
        .add(_player.playerEventStream.listen(_mediaHandler.updatePlayback));
    _subscriptions.add(_player.icyMetadataStream.listen((metadata) {
      if (!_isLive || _changingSource) return;
      final previousTitle = liveNowPlaying;
      _icyNowPlaying = _normalizeTitle(metadata?.info?.title);
      _onLiveTitleChanged(previousTitle);
    }));
    _subscriptions.add(_player.positionStream.listen((position) {
      if (_changingSource || _isEpisodeRestored) return;
      _position = position;
      // Streams without a duration can tick every 16 ms. There is no live
      // timeline, and listening time and system controls have their own clocks.
      if (_isLive) return;
      if (_webPositionTimer != null) {
        _webPositionAnchor = position;
        _webPositionAnchorTime = _now();
      }
      notifyListeners();
    }));
    _subscriptions.add(_player.durationStream.listen((duration) {
      if (_changingSource || _isEpisodeRestored) return;
      _duration = duration ?? Duration.zero;
      if (_currentEpisode != null) _mediaHandler.updateDuration(duration);
      notifyListeners();
    }));
    _subscriptions.add(_player.playerStateStream.listen((state) {
      if (!_changingSource && !_isEpisodeRestored && !hasError) {
        _updatePlayerState(state.processingState, state.playing);
      }
    }));
    _subscriptions.add(_player.errorStream.listen((error) {
      if (!_changingSource && !_isEpisodeRestored) {
        unawaited(_handlePlaybackFailure(error, _request));
      }
    }));
  }

  void _updatePlayerState(ProcessingState processing, bool playing) {
    if (_isLive) {
      if (!_liveActive || _reconnectTimer != null) return;
      if (processing == ProcessingState.completed ||
          processing == ProcessingState.idle) {
        _scheduleLiveReconnect(StateError('The live stream disconnected.'));
        return;
      }
      if (_isReconnecting) {
        if (processing != ProcessingState.ready || !playing) return;
        _clearLiveReconnect();
        _mediaHandler.updateLivePlayback(AudioProcessingState.ready,
            playing: true);
      }
    }

    final webStalledBuffering = _isWeb &&
        processing == ProcessingState.buffering &&
        playing &&
        !_isReconnecting;
    _state = switch (processing) {
      ProcessingState.loading => PlayerState.loading,
      ProcessingState.buffering => webStalledBuffering
          ? PlayerState.playing
          : (playing ? PlayerState.buffering : PlayerState.paused),
      ProcessingState.ready =>
        playing ? PlayerState.playing : PlayerState.paused,
      ProcessingState.completed || ProcessingState.idle => PlayerState.idle,
    };
    _syncWebPositionTicker(active: webStalledBuffering && !_isLive);
    final episode = _currentEpisode;
    if (processing == ProcessingState.completed && episode != null) {
      final pauseOnCompletion = _sleep.consumeEndOfEpisode();
      unawaited(_listening.stop());
      unawaited(_storageService.markEpisodeCompleted(episode.id));
      final target = _queue.complete(
        episode,
        sleepAtEnd: pauseOnCompletion,
        indexedShow: showIndex?.shows[episode.show]?.episodes,
        behavior: _storageService.endOfEpisodeBehavior,
        liveUrl: _liveStreamUrl,
      );
      if (target != null) {
        final request = _request;
        unawaited(Future.microtask(() async {
          if (request != _request) return;
          switch (target) {
            case PlayEpisode():
              await playEpisode(target.episode);
            case PlayLive():
              await playLiveStream(target.url);
          }
        }));
        return;
      }
      unawaited(_storageService.clearLastPlayedEpisode());
      _currentEpisode = null;
      _isLive = false;
      _icyNowPlaying = null;
      if (pauseOnCompletion) unawaited(_pauseForSleepTimer());
    }
    if (isPlaying) {
      _listening.start(live: _isLive);
    } else {
      unawaited(_listening.stop());
    }
    notifyListeners();
  }

  void _reportError(Object error) {
    _stopWebPositionTicker();
    _error = error.toString();
    _state = PlayerState.error;
    unawaited(_listening.stop());
    notifyListeners();
  }

  void _syncWebPositionTicker({required bool active}) {
    if (!active) {
      _stopWebPositionTicker();
      return;
    }
    if (_webPositionTimer != null) return;
    _webPositionAnchor = _position;
    _webPositionAnchorTime = _now();
    _webPositionTimer = Timer.periodic(_webPositionTick, (_) {
      final anchorTime = _webPositionAnchorTime;
      if (anchorTime == null ||
          _changingSource ||
          _isLive ||
          !isPlaying ||
          _player.processingState != ProcessingState.buffering) {
        _stopWebPositionTicker();
        return;
      }
      final elapsed = _now().difference(anchorTime);
      if (elapsed <= Duration.zero) return;
      var next = _webPositionAnchor + elapsed;
      if (_duration > Duration.zero && next > _duration) {
        next = _duration;
      }
      if (next != _position) {
        _position = next;
        notifyListeners();
      }
    });
  }

  void _stopWebPositionTicker() {
    _webPositionTimer?.cancel();
    _webPositionTimer = null;
    _webPositionAnchorTime = null;
  }

  void _clearLiveReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _isReconnecting = false;
    _reconnectAttempts = 0;
  }

  void _scheduleLiveReconnect(Object error) {
    final url = _activeLiveStreamUrl;
    if (!_isLive || !_liveActive || url == null || _reconnectTimer != null) {
      return;
    }
    if (_reconnectAttempts >= _liveReconnectDelays.length) {
      _clearLiveReconnect();
      _liveActive = false;
      _liveNeedsReconnect = true;
      _mediaHandler.updateLivePlayback(AudioProcessingState.error,
          errorMessage: error.toString());
      _reportError(error);
      return;
    }

    _isReconnecting = true;
    _error = null;
    _state = PlayerState.buffering;
    unawaited(_listening.stop());
    final request = _request;
    _reconnectTimer = Timer(_liveReconnectDelays[_reconnectAttempts++], () {
      _reconnectTimer = null;
      if (request == _request && _liveActive) {
        unawaited(_loadSource(url, releasePreviousSource: true));
      }
    });
    _mediaHandler.updateLivePlayback(AudioProcessingState.buffering,
        playing: true);
    notifyListeners();
  }

  PlayerState get state => _state;
  Episode? get currentEpisode => _currentEpisode;
  bool get isLive => _isLive;
  bool get isReconnecting => _isReconnecting;
  late final carLibrary =
      CarLibrary(_storageService, _downloadService, () => showIndex);
  AudioHandler get mediaHandler => _mediaHandler;

  List<Episode> get queue => _queue.items;
  bool get hasQueue => _queue.isNotEmpty;

  void addToQueue(Episode episode) {
    _queue.add(episode);
    notifyListeners();
  }

  void playNext(Episode episode) {
    _queue.add(episode, next: true);
    notifyListeners();
  }

  void removeFromQueueAt(int index) {
    _queue.removeAt(index);
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    _queue.reorder(oldIndex, newIndex);
    notifyListeners();
  }

  void clearQueue() {
    _queue.clear();
    notifyListeners();
  }

  Future<void> playQueuedAt(int index) => playEpisode(_queue.removeAt(index));

  String? get liveNowPlaying =>
      _isLive ? (_icyNowPlaying ?? _fallbackNowPlaying) : _fallbackNowPlaying;

  void updateLiveMetadata(String? title) {
    final previousTitle = liveNowPlaying;
    _fallbackNowPlaying = _normalizeTitle(title);
    _onLiveTitleChanged(previousTitle);
  }

  static String? _normalizeTitle(String? title) {
    final normalized = title?.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  void _onLiveTitleChanged(String? previousTitle) {
    if (liveNowPlaying == previousTitle) return;
    if (_isLive && !_changingSource && !hasError) {
      _mediaHandler.publish(_liveMediaItem());
    }
    notifyListeners();
  }

  MediaItem _liveMediaItem() {
    final title = liveNowPlaying;
    return MediaItem(
      id: 'live_stream',
      title: title ?? 'Bassdrive Live',
      artist: title == null ? '24/7 Drum & Bass Radio' : 'Bassdrive Live',
      album: title == null ? null : '24/7 Drum & Bass Radio',
      artUri: _artworkUri,
    );
  }

  /// Whether the episode is displayed from saved metadata before audio loads.
  bool get isEpisodeRestored => _isEpisodeRestored;

  Duration get position => _position;
  Duration get duration => _duration;
  String? get error => _error;
  bool get hasError => _error != null;
  bool get isPlaying => _state == PlayerState.playing;
  bool get isLoading =>
      _state == PlayerState.loading || _state == PlayerState.buffering;

  double get volume => _volume;
  bool get isMuted => _isMuted;
  double get effectiveVolume => _isMuted ? 0.0 : _volume;

  Future<void> setVolume(double volume) => _setVolume(volume, unmute: true);

  Future<void> adjustVolume(double delta) =>
      _setVolume(_volume + delta, unmute: delta > 0);

  Future<void> _setVolume(double volume, {required bool unmute}) async {
    _volume = volume.clamp(0.0, 1.0);
    if (unmute && _volume > 0) _isMuted = false;
    final applied = _applyVolume();
    final saved = _storageService.setPlaybackVolume(_volume);
    notifyListeners();
    await Future.wait([applied, saved]);
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    final applied = _applyVolume();
    notifyListeners();
    await applied;
  }

  Future<void> _applyVolume() async {
    try {
      await _player.setVolume(effectiveVolume * _sleep.scale);
    } catch (error) {
      debugPrint('Failed to set playback volume: $error');
    }
  }

  Duration? get sleepTimerRemaining => _sleep.remainingTime;
  bool get sleepTimerEndOfEpisode => _sleep.endOfEpisode;
  bool get hasSleepTimer => _sleep.isActive;

  void setSleepTimer(Duration duration) => _sleep.start(duration);
  void extendSleepTimer(Duration extra) => _sleep.extend(extra);

  void setSleepTimerEndOfEpisode() {
    if (!_isLive && _currentEpisode != null) _sleep.atEndOfEpisode();
  }

  void cancelSleepTimer() => _sleep.cancel();

  Future<void> _pauseForSleepTimer() async {
    if (_changingSource) _playOnSourceLoad = false;
    try {
      await pause();
    } catch (error) {
      debugPrint('Failed to pause for the sleep timer: $error');
    }
  }

  void restoreEpisode(
    Episode episode, {
    Duration position = Duration.zero,
    Duration duration = Duration.zero,
  }) {
    if (_isLive || _currentEpisode != null || _state != PlayerState.idle) {
      return;
    }

    _storageService.progressListenable.addListener(_refreshRestoredProgress);
    _isEpisodeRestored = true;
    _currentEpisode = episode;
    _isLive = false;
    _state = PlayerState.paused;
    _position = position;
    _duration = duration;
    _error = null;
    notifyListeners();
  }

  void _refreshRestoredProgress() {
    final episode = _currentEpisode;
    if (!_isEpisodeRestored || episode == null) return;
    final progress = _storageService.getProgressSync(episode.id);
    _position = progress == null || progress.isCompleted
        ? Duration.zero
        : progress.position;
    _duration = progress?.duration ?? Duration.zero;
    notifyListeners();
  }

  void _detachRestoredProgress() {
    _storageService.progressListenable.removeListener(_refreshRestoredProgress);
  }

  void setLiveStreamUrl(String? url) {
    _liveStreamUrl = url;
  }

  Future<void> playLiveStream(String url) {
    setLiveStreamUrl(url);
    return _startLivePlayback(url);
  }

  Future<void> _startLivePlayback(String url) {
    final releasePreviousSource = _isLive && (_isReconnecting || hasError);
    _clearLiveReconnect();
    _queue.setShow(null);
    _activeLiveStreamUrl = url;
    _liveActive = true;
    _liveNeedsReconnect = false;
    return _loadSource(url, releasePreviousSource: releasePreviousSource);
  }

  Future<void> playEpisode(
    Episode episode, {
    Duration? startPosition,
    List<Episode>? showEpisodes,
  }) {
    // Library rows and car controls can start a restored set without calling
    // play(). Its displayed position tracks sync until the listener seeks.
    if (_isEpisodeRestored && _currentEpisode?.id == episode.id) {
      startPosition ??= _position;
    }
    if (showEpisodes != null) _queue.setShow(showEpisodes);
    _clearLiveReconnect();
    _liveActive = false;
    _liveNeedsReconnect = false;
    return _loadSource(episode.encodedUrl,
        episode: episode, startPosition: startPosition);
  }

  Future<void> _saveOutgoing() async {
    final outgoing = _currentEpisode;
    if (outgoing != null &&
        !_isEpisodeRestored &&
        _position > Duration.zero &&
        _state == PlayerState.playing) {
      try {
        await _storageService.saveProgress(ListeningProgress(
          episodeId: outgoing.id,
          episodeName: outgoing.displayName,
          showName: outgoing.show,
          position: _position,
          duration: _duration > Duration.zero ? _duration : null,
          lastPlayed: _now(),
        ));
      } catch (_) {
        debugPrint('Could not save outgoing playback progress');
      }
    }
  }

  Future<void> _loadSource(String url,
      {Episode? episode,
      Duration? startPosition,
      bool releasePreviousSource = false}) async {
    if (_currentEpisode?.id != episode?.id) unawaited(_saveOutgoing());
    final shouldStopPrevious = releasePreviousSource ||
        _player.playing ||
        (_player.audioSource != null &&
            _player.processingState != ProcessingState.idle);
    final request = ++_request;
    _stopWebPositionTicker();
    unawaited(_listening.stop());
    _downloadService.cancelAutoDownloads();
    _changingSource = true;
    _playOnSourceLoad = true;
    _detachRestoredProgress();
    _isEpisodeRestored = false;
    _state = _isReconnecting ? PlayerState.buffering : PlayerState.loading;
    if (episode?.id != _currentEpisode?.id) _sleep.consumeEndOfEpisode();
    _currentEpisode = episode;
    _isLive = episode == null;
    _icyNowPlaying = null;
    _error = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    if (episode == null) {
      unawaited(_storageService.clearLastPlayedEpisode());
    } else {
      unawaited(_storageService.saveLastPlayedEpisode(episode));
    }
    notifyListeners();

    try {
      if (request != _request) return;
      if (shouldStopPrevious) {
        // Release the previous connection and reset playing state so the next
        // source loads cleanly and starts via _play() on every platform.
        await _player.stop();
        if (request != _request) return;
      }
      String? localPath;
      if (episode != null) {
        localPath = await _downloadService.getLocalPath(episode.id);
        if (startPosition == null) {
          final progress = await _storageService.getProgress(episode.id);
          if (progress != null &&
              !progress.isCompleted &&
              progress.position > Duration.zero) {
            startPosition = progress.position;
          }
        } else if (startPosition <= Duration.zero) {
          startPosition = null;
        }
      }
      if (request != _request) return;
      await _prepareArtwork();
      if (request != _request) return;
      final initialLiveTitle = liveNowPlaying;
      final previousIcy = episode == null ? _player.icyMetadata : null;
      final item = episode == null
          ? _liveMediaItem()
          : MediaItem(
              id: episode.id,
              title: episode.displayName,
              artist: episode.show,
              artUri: _artworkUri,
            );
      final source = AudioSource.uri(
          localPath == null
              ? Uri.parse(normalizeStreamUrl(url))
              : Uri.file(localPath),
          tag: item);
      _mediaHandler.publish(item);
      unawaited(_applyVolume());
      final seekAfterLoad = kIsWeb && startPosition != null;
      await _player.setAudioSource(
        source,
        initialPosition: seekAfterLoad ? null : startPosition,
      );
      if (request != _request) return;
      final length = _player.duration;
      if (startPosition != null &&
          length != null &&
          length > Duration.zero &&
          startPosition >= length) {
        startPosition = length > const Duration(seconds: 1)
            ? length - const Duration(seconds: 1)
            : Duration.zero;
        await _player.seek(startPosition);
        if (request != _request) return;
      } else if (seekAfterLoad) {
        try {
          await _player.seek(startPosition);
        } catch (seekError) {
          debugPrint('Failed to seek after web load: $seekError');
        }
        if (request != _request) return;
      }
      _position = _player.position;
      _duration = _player.duration ?? Duration.zero;
      if (_isLive) {
        // Native players may retain the prior source's ICY metadata until
        // the new stream delivers an update.
        final currentIcy = _player.icyMetadata;
        if (currentIcy != previousIcy) {
          _icyNowPlaying = _normalizeTitle(currentIcy?.info?.title);
        }
        if (liveNowPlaying != initialLiveTitle) {
          _mediaHandler.publish(_liveMediaItem());
        }
      } else {
        _mediaHandler.updateDuration(_player.duration);
      }
      _changingSource = false;
      if (_playOnSourceLoad) unawaited(_play(request));
      if (request != _request) return;
      _updatePlayerState(_player.processingState, _player.playing);
      if (request == _request &&
          episode != null &&
          localPath == null &&
          DownloadService.isSupported &&
          _storageService.autoDownloadEnabled) {
        unawaited(
            _downloadService.downloadEpisode(episode, type: DownloadType.auto));
      }
    } catch (e) {
      if (request != _request) return;
      _changingSource = false;
      await _handlePlaybackFailure(e, request, sourceLoadFailed: true);
    }
  }

  Future<void> _play(int request) async {
    final reconnectAttempts = _reconnectAttempts;
    try {
      await _player.play();
    } catch (e) {
      if (request != _request) return;
      // just_audio can emit ready/playing before its native play request
      // fails. In that case the failed attempt still counts toward the limit.
      if (_liveActive && _reconnectAttempts == 0 && !hasError) {
        _reconnectAttempts = reconnectAttempts;
      }
      await _handlePlaybackFailure(e, request);
    }
  }

  Future<void> _handlePlaybackFailure(Object error, int request,
      {bool sourceLoadFailed = false}) async {
    if (request != _request || (_isLive && !_liveActive)) return;

    // A browser can expire the original tap while the source loads. A
    // subsequent tap can play the loaded source directly with user activation.
    if (kIsWeb && !hasError && error.toString().contains('NotAllowedError')) {
      if (_isLive) {
        _clearLiveReconnect();
        _liveActive = false;
        _liveNeedsReconnect = sourceLoadFailed;
      }
      try {
        await _player.pause();
      } catch (pauseError) {
        if (request == _request) _reportError(pauseError);
        return;
      }
      if (request != _request || hasError) return;
      if (_isLive) {
        _setLivePaused();
      } else {
        _updatePlayerState(ProcessingState.ready, false);
      }
    } else if (_isLive) {
      _scheduleLiveReconnect(error);
    } else {
      _reportError(error);
    }
  }

  Future<void> play() async {
    final activeLiveUrl = _activeLiveStreamUrl;
    if (_isLive && _liveNeedsReconnect && activeLiveUrl != null) {
      await _startLivePlayback(activeLiveUrl);
      return;
    }
    if (_isLive && (_isReconnecting || _changingSource)) return;
    final episode = _currentEpisode;
    if (hasError && episode != null) {
      await playEpisode(episode);
    } else if (episode != null &&
        (_isEpisodeRestored || _player.audioSource == null)) {
      if (!_changingSource) {
        await playEpisode(episode, startPosition: _position);
      }
    } else if (_player.audioSource == null || hasError) {
      if (activeLiveUrl != null) await _startLivePlayback(activeLiveUrl);
    } else {
      if (_isLive) _liveActive = true;
      await _play(_request);
    }
  }

  Future<void> pause() async {
    _stopWebPositionTicker();
    if (!_isLive) {
      await _player.pause();
      return;
    }

    final request = ++_request;
    _clearLiveReconnect();
    _liveActive = false;
    _liveNeedsReconnect = true;
    _changingSource = true;
    unawaited(_listening.stop());
    try {
      await _player.stop();
    } finally {
      if (request == _request) {
        _changingSource = false;
        _setLivePaused();
      }
    }
  }

  void _setLivePaused() {
    _error = null;
    _state = PlayerState.paused;
    unawaited(_listening.stop());
    _mediaHandler.updateLivePlayback(AudioProcessingState.ready);
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_isLive && _liveNeedsReconnect) {
      await play();
    } else if (_isReconnecting ||
        (!_isEpisodeRestored && _player.playing && !hasError)) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    if (_currentEpisode != null &&
        (_isEpisodeRestored ||
            (!_changingSource && _player.audioSource == null))) {
      _detachRestoredProgress();
      _position = position;
      notifyListeners();
      return;
    }
    if (_webPositionTimer != null) {
      _webPositionAnchor = position;
      _webPositionAnchorTime = _now();
      _position = position;
      notifyListeners();
    }
    await _player.seek(position);
  }

  Future<void> stop() async {
    unawaited(_saveOutgoing());
    final request = ++_request;
    _stopWebPositionTicker();
    _queue.setShow(null);
    _clearLiveReconnect();
    _liveActive = false;
    _liveNeedsReconnect = false;
    _changingSource = true;
    unawaited(_listening.stop());
    await _player.stop();
    if (request != _request) return;
    _changingSource = false;
    _sleep.consumeEndOfEpisode();
    _detachRestoredProgress();
    _isEpisodeRestored = false;
    unawaited(_storageService.clearLastPlayedEpisode());
    _error = null;
    _currentEpisode = null;
    _isLive = false;
    _icyNowPlaying = null;
    _state = PlayerState.idle;
    _mediaHandler.publish(null);
    unawaited(_listening.stop());
    notifyListeners();
  }

  Future<void> skipForward(Duration duration) async {
    final newPosition = _position + duration;
    await seek(newPosition < _duration ? newPosition : _duration);
  }

  Future<void> skipBackward(Duration duration) async {
    final newPosition = _position - duration;
    await seek(newPosition > Duration.zero ? newPosition : Duration.zero);
  }

  @override
  void dispose() {
    _detachRestoredProgress();
    _clearLiveReconnect();
    _stopWebPositionTicker();
    _sleep.dispose();
    unawaited(_listening.stop());
    ++_request;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _player.dispose();
    super.dispose();
  }
}

class _PlayerMediaHandler extends BaseAudioHandler with SeekHandler {
  _PlayerMediaHandler(this._service);

  final AudioPlayerService _service;

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
          [Map<String, dynamic>? options]) =>
      _service.carLibrary.browse(parentMediaId);

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    if (mediaId == CarLibrary.live) return _service._liveMediaItem();
    final episode = await _service.carLibrary.resolve(mediaId);
    return episode == null ? null : _service.carLibrary.item(episode);
  }

  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    final library = _service.carLibrary;
    final request = _service._request;
    if (mediaId == CarLibrary.live) {
      if (_service._liveStreamUrl == null) await library.prepare?.call(false);
      if (request != _service._request) return;
      final url = _service._liveStreamUrl;
      if (url != null) {
        await _service.playLiveStream(url);
        if (!_service.hasError) return;
      }
    } else {
      final episode = await library.resolve(mediaId);
      if (request != _service._request) return;
      if (episode != null) {
        await _service.playEpisode(episode);
        if (!_service.hasError) return;
      }
    }
    updateLivePlayback(AudioProcessingState.error,
        errorMessage:
            'Playback unavailable. Check your connection and try again.');
  }

  // audio_service forwards these updates to the OS independently of the source.
  void publish(MediaItem? item) {
    queue.add(item == null ? [] : [item]);
    mediaItem.add(item);
  }

  void updateDuration(Duration? duration) {
    final item = mediaItem.value;
    if (item != null && duration != null && item.duration != duration) {
      publish(item.copyWith(duration: duration));
    }
  }

  void updatePlayback(PlayerEvent playerEvent) {
    final event = playerEvent.playbackEvent;
    if (_service._changingSource &&
        (event.processingState == ProcessingState.idle ||
            event.processingState == ProcessingState.completed)) {
      return;
    }
    if (_service.isLive &&
        (_service._liveNeedsReconnect ||
            _service.isReconnecting ||
            (_service._liveActive &&
                (event.errorCode != null ||
                    event.processingState == ProcessingState.idle ||
                    event.processingState == ProcessingState.completed)))) {
      return;
    }
    final processingState = event.errorCode != null
        ? AudioProcessingState.error
        : switch (event.processingState) {
            ProcessingState.idle => AudioProcessingState.idle,
            ProcessingState.loading => AudioProcessingState.loading,
            ProcessingState.buffering => AudioProcessingState.buffering,
            ProcessingState.ready => AudioProcessingState.ready,
            ProcessingState.completed => AudioProcessingState.completed,
          };
    final playing = playerEvent.playing &&
        processingState != AudioProcessingState.idle &&
        processingState != AudioProcessingState.completed;
    playbackState.add(PlaybackState(
      processingState: processingState,
      playing: playing,
      controls: [
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.stop
      ],
      androidCompactActionIndices: const [0],
      systemActions: {
        if (!_service.isLive) ...{
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
      },
      updatePosition: event.updatePosition,
      updateTime: event.updateTime,
      bufferedPosition: event.bufferedPosition,
      queueIndex: event.currentIndex,
      errorCode: event.errorCode,
      errorMessage: event.errorMessage,
    ));
  }

  void updateLivePlayback(AudioProcessingState state,
      {bool playing = false, String? errorMessage}) {
    playbackState.add(PlaybackState(
      processingState: state,
      playing: playing,
      controls: [
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.stop,
      ],
      androidCompactActionIndices: const [0],
      errorMessage: errorMessage,
    ));
  }

  @override
  Future<void> play() async {
    if (!_service.isLive &&
        _service._player.processingState == ProcessingState.completed) {
      await seek(Duration.zero);
    }
    await _service.play();
  }

  @override
  Future<void> pause() => _service.pause();

  @override
  Future<void> stop() => _service.stop();

  @override
  Future<void> seek(Duration position) => _service.seek(position);
}
