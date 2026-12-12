import 'dart:async';

import 'package:flutter/foundation.dart';

class ListeningTimeTracker {
  ListeningTimeTracker({required this.now, required this.save});

  final DateTime Function() now;
  final Future<void> Function(bool live, Duration elapsed) save;

  Timer? _timer;
  DateTime? _start;
  bool _live = false;
  Future<void> _writes = Future.value();
  final _remainder = <bool, Duration>{};

  void start({required bool live}) {
    if (_start != null && _live == live) return;
    final instant = now();
    _flush(instant);
    _live = live;
    _start = instant;
    _timer ??= Timer.periodic(
      const Duration(seconds: 10),
      (_) => _flush(now()),
    );
  }

  void _flush(DateTime instant) {
    final start = _start;
    if (start == null || !instant.isAfter(start)) return;
    _start = instant;
    // Storage counts whole seconds. Carry fractions separately for each source.
    final live = _live;
    final elapsed =
        instant.difference(start) + (_remainder[live] ?? Duration.zero);
    final whole = Duration(seconds: elapsed.inSeconds);
    _remainder[live] = elapsed - whole;
    if (whole == Duration.zero) return;
    _writes = _writes.then((_) async {
      try {
        await save(live, whole);
      } catch (error) {
        debugPrint('Error saving listening time: $error');
      }
    });
  }

  Future<void> stop() {
    _timer?.cancel();
    _timer = null;
    if (_start != null) _flush(now());
    _start = null;
    return _writes;
  }
}
