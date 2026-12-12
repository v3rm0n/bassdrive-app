import 'dart:async';

class SleepTimer {
  SleepTimer({
    required this.now,
    required this.applyVolume,
    required this.pause,
    required this.onChanged,
  });

  final DateTime Function() now;
  final Future<void> Function() applyVolume;
  final Future<void> Function() pause;
  final void Function() onChanged;

  double get scale => _scale;

  static const _maxFade = Duration(seconds: 5);
  static const _fadeTick = Duration(milliseconds: 100);
  Timer? _timer;
  DateTime? _deadline;
  Duration _fadeDuration = Duration.zero;
  double _scale = 1.0;
  bool _endOfEpisode = false;

  Duration? get remainingTime {
    final remaining = _deadline?.difference(now());
    return remaining?.isNegative == true ? Duration.zero : remaining;
  }

  bool get endOfEpisode => _endOfEpisode;
  bool get isActive =>
      remainingTime != null || endOfEpisode;

  void start(Duration duration) {
    _clear();
    if (duration.isNegative) duration = Duration.zero;
    _deadline = now().add(duration);
    _fadeDuration = duration < _maxFade ? duration : _maxFade;
    _schedule(remainingTime!);
    onChanged();
  }

  void extend(Duration extra) {
    start((remainingTime ?? Duration.zero) + extra);
  }

  void atEndOfEpisode() {
    _clear();
    _endOfEpisode = true;
    onChanged();
  }

  void cancel() {
    _clear();
    onChanged();
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    _deadline = null;
    _endOfEpisode = false;
    unawaited(_setScale(1.0));
  }

  void _schedule(Duration remaining) {
    final untilFade = remaining - _fadeDuration;
    final interval =
        untilFade > Duration.zero ? const Duration(seconds: 1) : _fadeTick;
    final untilNext = untilFade > Duration.zero ? untilFade : remaining;
    final delay = untilNext < interval ? untilNext : interval;
    _timer = Timer(delay, () => unawaited(_tick()));
  }

  Future<void> _tick() async {
    final deadline = _deadline!;
    final remaining = remainingTime!;
    if (remaining == Duration.zero) {
      await _setScale(0.0);
      if (!identical(_deadline, deadline)) return;
      await pause();
      if (identical(_deadline, deadline)) cancel();
      return;
    }

    if (remaining <= _fadeDuration) {
      unawaited(_setScale(
        remaining.inMicroseconds / _fadeDuration.inMicroseconds,
      ));
    }
    _schedule(remaining);
    onChanged();
  }

  Future<void> _setScale(double scale) async {
    if (_scale == scale) return;
    _scale = scale;
    await applyVolume();
  }

  bool consumeEndOfEpisode() {
    final wasSet = _endOfEpisode;
    _endOfEpisode = false;
    return wasSet;
  }

  void dispose() {
    _timer?.cancel();
    _deadline = null;
  }
}
