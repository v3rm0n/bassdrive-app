import 'scheduled_show.dart';
import 'show.dart';

/// Index the two spellings accepted by [matchesShowName] once per archive.
/// The first show in archive order wins, even if a later match is exact.
class ScheduleShowIndex {
  ScheduleShowIndex(Iterable<Show> shows) {
    for (final show in shows) {
      _add(show.name, show);
      final title = _stripHostSuffix(show.name);
      if (title != show.name) _add(title, show);
    }
  }

  final _byName = <String, Show>{};

  void _add(String name, Show show) {
    final key = _normalizeShowName(name);
    if (key.isNotEmpty) _byName.putIfAbsent(key, () => show);
  }

  Show? match(ScheduledShow slot) => _byName[_normalizeShowName(slot.name)];
}

/// Resolves a [ScheduledShow] to its matching archive [Show], if one exists.
Show? matchArchiveShow(ScheduledShow scheduled, Iterable<Show> archiveShows) {
  return archiveShows
      .where((show) => matchesShowName(scheduled.name, show.name))
      .firstOrNull;
}

bool matchesShowName(String scheduled, String archive) {
  final target = _normalizeShowName(scheduled);
  return target.isNotEmpty &&
      (target == _normalizeShowName(archive) ||
          target == _normalizeShowName(_stripHostSuffix(archive)));
}

final _hostSeparator = RegExp(r'\s+(?:-|with)\s+', caseSensitive: false);
final _punctuation = RegExp(r'[^a-z0-9]+');
final _article = RegExp(r'^the\s+');

String _stripHostSuffix(String name) {
  final match = _hostSeparator.firstMatch(name);
  return match == null ? name : name.substring(0, match.start);
}

String _normalizeShowName(String name) {
  final collapsed = name.toLowerCase().replaceAll(_punctuation, ' ').trim();
  return collapsed.replaceFirst(_article, '');
}

enum SlotPhase { aired, onAir, upNext, upcoming }

// Calendar offsets must not assume every local day lasts 24 hours.
DateTime localDay(DateTime instant, {int offset = 0}) {
  final local = instant.toLocal();
  return DateTime(local.year, local.month, local.day + offset);
}

int countdownMinutes(Duration duration) =>
    (duration.inMicroseconds / Duration.microsecondsPerMinute)
        .ceil()
        .clamp(1, 999999)
        .toInt();

Duration nextBroadcastTick(DateTime now, DateTime boundary) {
  final remaining = boundary.difference(now);
  if (remaining <= Duration.zero) return Duration.zero;
  final midnight = localDay(now, offset: 1).difference(now);
  if (localDay(boundary) != localDay(now)) return midnight;
  final remainder = remaining.inMicroseconds % Duration.microsecondsPerMinute;
  return remainder == 0
      ? const Duration(minutes: 1)
      : Duration(microseconds: remainder);
}

class BroadcastSchedule {
  BroadcastSchedule(Iterable<ScheduledShow> shows, this.now) {
    final today = localDay(now);
    for (final show in shows) {
      if (!show.end.isAfter(today)) continue;
      byDay.putIfAbsent(localDay(show.start), () => []).add(show);
      if (show.start.isAfter(now)) {
        if (_next.isEmpty || show.start.isBefore(_next.first.start)) {
          _next.clear();
        }
        if (_next.isEmpty || show.start.isAtSameMomentAs(_next.first.start)) {
          _next.add(show);
        }
      } else if (show.end.isAfter(now)) {
        _live.add(show);
      }
    }
    days = byDay.keys.toList()..sort();
  }

  final DateTime now;
  final byDay = <DateTime, List<ScheduledShow>>{};
  late final List<DateTime> days;
  final _live = <ScheduledShow>[];
  final _next = <ScheduledShow>[];

  bool get onAirFallback => _next.isEmpty && _live.isNotEmpty;
  List<ScheduledShow> get readout => _next.isEmpty ? _live : _next;
  DateTime? get liveDay => _live.isEmpty ? null : localDay(_live.first.start);
  DateTime? get initialDay =>
      liveDay ??
      (_next.isEmpty ? days.firstOrNull : localDay(_next.first.start));

  DateTime get boundary => onAirFallback
      ? _live.map((show) => show.end).reduce((a, b) => a.isBefore(b) ? a : b)
      : _next.first.start;

  SlotPhase phaseFor(ScheduledShow show) {
    if (!show.end.isAfter(now)) return SlotPhase.aired;
    if (!show.start.isAfter(now)) return SlotPhase.onAir;
    if (_next.isNotEmpty && show.start.isAtSameMomentAs(_next.first.start)) {
      return SlotPhase.upNext;
    }
    return SlotPhase.upcoming;
  }
}
