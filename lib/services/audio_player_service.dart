import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' hide PlayerState;
import '../models/episode.dart';
import '../services/storage_service.dart';
import '../services/download_service.dart';
import '../services/local_file_store.dart';

enum PlayerState { idle, loading, playing, paused, buffering, error }

class AudioPlayerService extends ChangeNotifier {
  final AudioPlayer _player;
  late final _PlayerMediaHandler _mediaHandler = _PlayerMediaHandler(this);
  final StorageService _storageService = StorageService();
  final DownloadService _downloadService;
  final DateTime Function() _now;
  int _request = 0;
  bool _changingSource = false;
  bool _playOnSourceLoad = true;
  final _subscriptions = <StreamSubscription<dynamic>>[];

  PlayerState _state = PlayerState.idle;
  Episode? _currentEpisode;
  String? _liveStreamUrl;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isLive = false;
  String? _icyNowPlaying;
  String? _fallbackNowPlaying;
  bool _isEpisodeRestored = false;
  String? _error;
  final double _volume = 1.0;

  static const _maxSleepFade = Duration(seconds: 5);
  static const _sleepFadeTick = Duration(milliseconds: 100);
  Timer? _sleepTimer;
  DateTime? _sleepDeadline;
  Duration _sleepFadeDuration = Duration.zero;
  double _sleepVolumeScale = 1.0;
  bool _sleepTimerEndOfEpisode = false;

  // Artwork cache for iOS lock screen
  Uri? _artworkUri;
  bool _artworkPrepared = false;

  // Listening time tracking
  DateTime? _playbackStartTime;
  Timer? _listeningTimeTimer;
  static const _listeningTimeInterval = Duration(seconds: 10);

  AudioPlayerService({
    AudioPlayer? player,
    DownloadService? downloads,
    DateTime Function()? now,
  })  : _player = player ?? AudioPlayer(),
        _downloadService = downloads ?? DownloadService(),
        _now = now ?? DateTime.now {
    _initializePlayer();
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
      final bytes = byteData.buffer.asUint8List();
      _artworkUri = await LocalFileStore.writeTempAssetFile(
        'bassdrive_artwork.png',
        bytes,
      );
      _artworkPrepared = true;
    } catch (e) {
      debugPrint('Failed to prepare artwork: $e');
    }
  }

  /// Upgrades known Bassdrive archive HTTP URLs to HTTPS so playback works
  /// on Web (no mixed content) and iOS App Transport Security.
  static String normalizeStreamUrl(String url) {
    const httpArchivePrefix = 'http://archives.bassdrivearchive.com/';
    if (url.startsWith(httpArchivePrefix)) {
      return 'https://archives.bassdrivearchive.com/${url.substring(httpArchivePrefix.length)}';
    }
    return url;
  }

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
      if (!_changingSource && !_isEpisodeRestored) _reportError(error);
    }));
  }

  void _updatePlayerState(ProcessingState processing, bool playing) {
    _state = switch (processing) {
      ProcessingState.loading => PlayerState.loading,
      ProcessingState.buffering =>
        playing ? PlayerState.buffering : PlayerState.paused,
      ProcessingState.ready =>
        playing ? PlayerState.playing : PlayerState.paused,
      ProcessingState.completed || ProcessingState.idle => PlayerState.idle,
    };
    if (processing == ProcessingState.completed) {
      final episode = _currentEpisode;
      final pauseOnCompletion = _sleepTimerEndOfEpisode;
      _sleepTimerEndOfEpisode = false;
      _stopListeningTimeTracking();
      unawaited(_storageService.clearLastPlayedEpisode());
      if (episode != null) {
        unawaited(_storageService.markEpisodeCompleted(episode.id));
      }
      _currentEpisode = null;
      _isLive = false;
      _icyNowPlaying = null;
      if (pauseOnCompletion) unawaited(_pauseForSleepTimer());
    }
    if (isPlaying) {
      _startListeningTimeTracking();
    } else {
      _stopListeningTimeTracking();
    }
    notifyListeners();
  }

  void _reportError(Object error) {
    _error = error.toString();
    _state = PlayerState.error;
    _stopListeningTimeTracking();
    notifyListeners();
  }

  void _startListeningTimeTracking() {
    if (_playbackStartTime != null) return;
    _playbackStartTime = DateTime.now();

    // Start a periodic timer to save listening time every 10 seconds
    _listeningTimeTimer = Timer.periodic(_listeningTimeInterval, (_) {
      _saveListeningTimeChunk();
    });
  }

  void _stopListeningTimeTracking() {
    // Save any accumulated time
    _saveListeningTimeChunk();

    // Cancel the timer
    _listeningTimeTimer?.cancel();
    _listeningTimeTimer = null;
    _playbackStartTime = null;
  }

  void _saveListeningTimeChunk() {
    if (_playbackStartTime == null) return;

    final now = DateTime.now();
    final elapsed = now.difference(_playbackStartTime!);

    if (elapsed.inSeconds > 0) {
      if (_isLive) {
        _storageService.addLiveStreamListeningTime(elapsed);
      } else {
        _storageService.addArchivesListeningTime(elapsed);
      }
    }

    // Reset the start time
    _playbackStartTime = now;
  }

  PlayerState get state => _state;
  Episode? get currentEpisode => _currentEpisode;
  bool get isLive => _isLive;
  AudioHandler get mediaHandler => _mediaHandler;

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

  Duration? get sleepTimerRemaining {
    final remaining = _sleepDeadline?.difference(_now());
    return remaining?.isNegative == true ? Duration.zero : remaining;
  }

  bool get sleepTimerEndOfEpisode => _sleepTimerEndOfEpisode;
  bool get hasSleepTimer =>
      sleepTimerRemaining != null || sleepTimerEndOfEpisode;

  void setSleepTimer(Duration duration) {
    _clearSleepTimer();
    if (duration.isNegative) duration = Duration.zero;
    _sleepDeadline = _now().add(duration);
    _sleepFadeDuration = duration < _maxSleepFade ? duration : _maxSleepFade;
    _scheduleSleepTick(sleepTimerRemaining!);
    notifyListeners();
  }

  void extendSleepTimer(Duration extra) {
    setSleepTimer((sleepTimerRemaining ?? Duration.zero) + extra);
  }

  void setSleepTimerEndOfEpisode() {
    if (_isLive || _currentEpisode == null) return;
    _clearSleepTimer();
    _sleepTimerEndOfEpisode = true;
    notifyListeners();
  }

  void cancelSleepTimer() {
    _clearSleepTimer();
    notifyListeners();
  }

  void _clearSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepDeadline = null;
    _sleepTimerEndOfEpisode = false;
    unawaited(_setSleepVolumeScale(1.0));
  }

  void _scheduleSleepTick(Duration remaining) {
    final untilFade = remaining - _sleepFadeDuration;
    final interval =
        untilFade > Duration.zero ? const Duration(seconds: 1) : _sleepFadeTick;
    final untilNext = untilFade > Duration.zero ? untilFade : remaining;
    final delay = untilNext < interval ? untilNext : interval;
    _sleepTimer = Timer(delay, () => unawaited(_tickSleepTimer()));
  }

  Future<void> _tickSleepTimer() async {
    final deadline = _sleepDeadline!;
    final remaining = sleepTimerRemaining!;
    if (remaining == Duration.zero) {
      unawaited(_setSleepVolumeScale(0.0));
      await _pauseForSleepTimer();
      if (identical(_sleepDeadline, deadline)) cancelSleepTimer();
      return;
    }

    if (remaining <= _sleepFadeDuration) {
      unawaited(_setSleepVolumeScale(
        remaining.inMicroseconds / _sleepFadeDuration.inMicroseconds,
      ));
    }
    _scheduleSleepTick(remaining);
    notifyListeners();
  }

  Future<void> _setSleepVolumeScale(double scale) async {
    if (_sleepVolumeScale == scale) return;
    _sleepVolumeScale = scale;
    try {
      await _player.setVolume(_volume * scale);
    } catch (error) {
      debugPrint('Failed to set sleep timer volume: $error');
    }
  }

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

    _isEpisodeRestored = true;
    _currentEpisode = episode;
    _isLive = false;
    _state = PlayerState.paused;
    _position = position;
    _duration = duration;
    _error = null;
    notifyListeners();
  }

  Future<void> playLiveStream(String url) {
    _liveStreamUrl = url;
    return _loadSource(url);
  }

  Future<void> playEpisode(Episode episode, {Duration? startPosition}) =>
      _loadSource(episode.encodedUrl,
          episode: episode, startPosition: startPosition);

  Future<void> _loadSource(String url,
      {Episode? episode, Duration? startPosition}) async {
    final request = ++_request;
    _stopListeningTimeTracking();
    _downloadService.cancelAutoDownloads();
    _changingSource = true;
    _playOnSourceLoad = true;
    _isEpisodeRestored = false;
    _state = PlayerState.loading;
    if (episode?.id != _currentEpisode?.id) _sleepTimerEndOfEpisode = false;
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
      String? localPath;
      if (episode != null) {
        localPath = await _downloadService.getLocalPath(episode.id);
        if (startPosition == null) {
          final progress = await _storageService.getProgress(episode.id);
          startPosition = progress != null && !progress.isCompleted
              ? progress.position
              : Duration.zero;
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
      await _player.setAudioSource(source, initialPosition: startPosition);
      if (request != _request) return;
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
      _updatePlayerState(_player.processingState, _player.playing);
      if (episode != null &&
          localPath == null &&
          DownloadService.isSupported &&
          _storageService.autoDownloadEnabled) {
        unawaited(
            _downloadService.downloadEpisode(episode, type: DownloadType.auto));
      }
    } catch (e) {
      if (request != _request) return;
      _changingSource = false;
      _reportError(e);
    }
  }

  Future<void> _play(int request) async {
    try {
      await _player.play();
    } catch (e) {
      if (request != _request) return;
      // A browser can expire the original tap while the episode loads.
      // Keep the loaded source so the player's Play button can start it.
      if (kIsWeb && !hasError && e.toString().contains('NotAllowedError')) {
        try {
          await _player.pause();
        } catch (pauseError) {
          if (request == _request) _reportError(pauseError);
          return;
        }
        if (request == _request && !hasError) {
          _updatePlayerState(ProcessingState.ready, false);
        }
        return;
      }
      _reportError(e);
    }
  }

  Future<void> play() async {
    final episode = _currentEpisode;
    if (hasError && episode != null) {
      await playEpisode(episode);
    } else if (episode != null &&
        (_isEpisodeRestored || _player.audioSource == null)) {
      if (!_changingSource) {
        await playEpisode(episode, startPosition: _position);
      }
    } else if (_player.audioSource == null || hasError) {
      if (_liveStreamUrl != null) await playLiveStream(_liveStreamUrl!);
    } else {
      await _play(_request);
    }
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> togglePlayPause() async {
    if (!_isEpisodeRestored && _player.playing && !hasError) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    if (_currentEpisode != null &&
        (_isEpisodeRestored ||
            (!_changingSource && _player.audioSource == null))) {
      _position = position;
      notifyListeners();
      return;
    }
    await _player.seek(position);
  }

  Future<void> stop() async {
    final request = ++_request;
    _changingSource = true;
    _stopListeningTimeTracking();
    await _player.stop();
    if (request != _request) return;
    _changingSource = false;
    _sleepTimerEndOfEpisode = false;
    _isEpisodeRestored = false;
    unawaited(_storageService.clearLastPlayedEpisode());
    _error = null;
    _currentEpisode = null;
    _isLive = false;
    _icyNowPlaying = null;
    _state = PlayerState.idle;
    _mediaHandler.publish(null);
    _stopListeningTimeTracking();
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
    _sleepTimer?.cancel();
    _sleepDeadline = null;
    _stopListeningTimeTracking();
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

  @override
  Future<void> play() async {
    if (_service._player.processingState == ProcessingState.completed) {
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
