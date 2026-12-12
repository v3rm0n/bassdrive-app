import 'broadcast_schedule.dart';
import 'episode.dart';
import 'scheduled_show.dart';
import 'show_index.dart';

class LiveMoment {
  LiveMoment(DateTime time,
      {this.title,
      this.shows = const [],
      this.note = '',
      this.selection,
      this.adjustment = 0})
      : time = time.toUtc();

  final DateTime time;
  final String? title;
  final List<ScheduledShow> shows;
  String note;
  Episode? selection;
  int adjustment;

  factory LiveMoment.capture(
      DateTime now, String? title, List<ScheduledShow> schedule) {
    final slots = BroadcastSchedule(schedule, now);
    return LiveMoment(now,
        title: title,
        shows: schedule
            .where((slot) => slots.phaseFor(slot) == SlotPhase.onAir)
            .toList());
  }

  ScheduledShow? _broadcast(Episode episode) {
    for (final slot in shows) {
      final start = slot.start.toUtc();
      final date = episode.date;
      if (date != null &&
          date.year == start.year &&
          date.month == start.month &&
          date.day == start.day &&
          matchesShowName(slot.name, episode.show)) {
        return slot;
      }
    }
    return null;
  }

  List<Episode> suggestions(ShowIndex index) => [
        for (final episode in index.episodes.values)
          if (_broadcast(episode) != null) episode,
      ];

  Duration offset(Episode episode, {Duration? duration}) {
    final slot = _broadcast(episode) ?? shows.firstOrNull;
    final estimate =
        slot == null ? 0 : time.difference(slot.start).inSeconds - 10;
    final seconds = (estimate < 0 ? 0 : estimate) + adjustment;
    final limit = duration == null || duration.inSeconds < 1
        ? 2147483647
        : duration.inSeconds - 1;
    return Duration(seconds: seconds.clamp(0, limit));
  }

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'title': title,
        'note': note,
        'shows': shows.map((s) => s.toJson()).toList(),
        'selection': selection?.toJson(),
        'adjustment': adjustment,
      };

  factory LiveMoment.fromJson(Map<String, dynamic> json) => LiveMoment(
      DateTime.parse(json['time']),
      title: json['title'],
      note: json['note'],
      shows:
          (json['shows'] as List).map(ScheduledShow.tryParse).nonNulls.toList(),
      selection: json['selection'] == null
          ? null
          : Episode.fromJson(json['selection']),
      adjustment: json['adjustment']);
}
