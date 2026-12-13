import 'package:bassdrive_radio/models/broadcast_schedule.dart';
import 'package:bassdrive_radio/models/scheduled_show.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final midnight = DateTime(2026, 3, 29);
  ScheduledShow slot(int start, int end) => ScheduledShow(
        name: 'Ebb & Flow',
        start: midnight.add(Duration(minutes: start)),
        end: midnight.add(Duration(minutes: end)),
      );

  test('overnight live slot keeps its start day and shares the next start', () {
    final live = slot(-20, 40);
    final next = slot(10, 50);
    final other = slot(10, 60);
    final schedule = BroadcastSchedule([live, next, other], midnight);
    expect(schedule.initialDay, DateTime(2026, 3, 28));
    expect(schedule.phaseFor(live), SlotPhase.onAir);
    expect(schedule.phaseFor(other), SlotPhase.upNext);
    expect(schedule.readout, [next, other]);
    final last = BroadcastSchedule([live, next, other], next.start);
    expect(last.onAirFallback, isTrue);
    expect(last.boundary, live.end);
    expect(last.phaseFor(next), SlotPhase.onAir);
    expect(BroadcastSchedule([other], other.end).readout, isEmpty);
    expect(BroadcastSchedule([], midnight).initialDay, isNull);
  });

  test('calendar offsets span spring and autumn clock changes', () {
    for (final date in [DateTime(2026, 3, 29), DateTime(2026, 10, 25)]) {
      final tomorrow = DateTime(date.year, date.month, date.day + 1);
      expect(localDay(date, offset: 1), tomorrow);
      expect(localDay(tomorrow, offset: -1), date);
    }
    final start = DateTime.parse('2026-03-29T02:45:00+02:00');
    final end = DateTime.parse('2026-03-29T04:15:00+03:00');
    expect(countdownMinutes(end.difference(start)), 30);
    expect(nextBroadcastTick(midnight, slot(0, 1).end),
        const Duration(minutes: 1));
    expect(countdownMinutes(const Duration(seconds: 61)), 2);
  });

  test('archive match strips host and article, unknown titles stay unmatched',
      () {
    final show = Show(name: 'The Ebb Flow with DJ', episodes: const []);
    expect(matchArchiveShow(slot(0, 1), [show]), same(show));
    expect(
        matchArchiveShow(slot(0, 1), [
          Show(name: 'Different', episodes: const []),
        ]),
        isNull);
  });

  test('schedule index preserves first match and ignores empty names', () {
    final first = Show(name: 'The Ebb Flow with DJ', episodes: const []);
    final exact = Show(name: 'Ebb & Flow', episodes: const []);
    final index = ScheduleShowIndex([
      first,
      exact,
      Show(name: '---', episodes: const []),
    ]);
    expect(index.match(slot(0, 1)), same(first));
    expect(
        index.match(
            ScheduledShow(name: '?!', start: midnight, end: slot(0, 1).end)),
        isNull);
  });
}
