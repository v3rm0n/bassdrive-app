import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/services/playback/listening_time_tracker.dart';
import 'package:bassdrive_radio/services/playback/playback_queue.dart';
import 'package:bassdrive_radio/services/playback/sleep_timer.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Episode episode(String name) =>
      Episode(name: name, show: 'Show', url: name, encodedUrl: name);

  test(
      'next in show uses newly loaded days unless the current recording is missing',
      () {
    final current = episode('current');
    final oldNext = episode('old next');
    final newNext = episode('new next');
    final queue = PlaybackQueue()..setShow([current, oldNext]);

    Episode nextFrom(List<Episode> indexedShow) {
      final target = queue.complete(
        current,
        sleepAtEnd: false,
        behavior: EndOfEpisodeBehavior.nextInShow,
        liveUrl: null,
        indexedShow: indexedShow,
      );
      return (target as PlayEpisode).episode;
    }

    expect(nextFrom([current, newNext, oldNext]), newNext);
    expect(nextFrom([newNext]), oldNext);
  });

  test(
      'sleep at completion preserves manual priority, show order and live handoff',
      () {
    final current = episode('current');
    final next = episode('next');
    final manual = episode('manual');
    final queue = PlaybackQueue()
      ..setShow([current, next])
      ..add(next)
      ..add(manual)
      ..add(next, next: true)
      ..reorder(0, 2);
    expect(queue.items, [manual, next]);
    final sleep = SleepTimer(
      now: DateTime.now,
      applyVolume: () async {},
      pause: () async {},
      onChanged: () {},
    )..atEndOfEpisode();
    addTearDown(sleep.dispose);

    PlaybackTarget? complete(EndOfEpisodeBehavior behavior) => queue.complete(
          current,
          sleepAtEnd: sleep.consumeEndOfEpisode(),
          behavior: behavior,
          liveUrl: 'live',
        );

    expect(complete(EndOfEpisodeBehavior.handoffToLive), isNull);
    expect(queue.items, [manual, next]);
    expect(sleep.isActive, isFalse);
    expect((complete(EndOfEpisodeBehavior.nextInShow) as PlayEpisode).episode,
        manual);
    queue.clear();
    expect((complete(EndOfEpisodeBehavior.nextInShow) as PlayEpisode).episode,
        next);
    expect(
        (complete(EndOfEpisodeBehavior.handoffToLive) as PlayLive).url, 'live');
    expect(complete(EndOfEpisodeBehavior.stop), isNull);
  });

  testWidgets('fade can be extended, cancelled and expires at zero volume',
      (tester) async {
    final pauses = <double>[];
    late SleepTimer timer;
    timer = SleepTimer(
      now: tester.binding.clock.now,
      applyVolume: () async {},
      pause: () async => pauses.add(timer.scale),
      onChanged: () {},
    );
    timer.start(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(timer.scale, closeTo(0.5, 0.001));
    timer.extend(const Duration(seconds: 10));
    expect(timer.scale, 1);
    expect(timer.remainingTime, const Duration(seconds: 11));
    timer.cancel();
    await tester.pump(const Duration(seconds: 12));
    expect(pauses, isEmpty);
    timer.start(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(pauses, [0.0]);
    expect(timer.scale, 1);
    expect(timer.isActive, isFalse);
    timer.start(const Duration(seconds: 1));
    timer.dispose();
    await tester.pump(const Duration(seconds: 2));
    expect(pauses, hasLength(1));
  });

  testWidgets('periodic saves and transitions count only the outgoing source',
      (tester) async {
    final saved = <(bool, int)>[];
    final tracker = ListeningTimeTracker(
      now: tester.binding.clock.now,
      save: (live, elapsed) async => saved.add((live, elapsed.inSeconds)),
    );
    tracker.start(live: true);
    await tester.pump(const Duration(seconds: 4));
    tracker.start(live: true);
    await tester.pump(const Duration(milliseconds: 12500));
    tracker.start(live: false);
    await tester.pump(const Duration(seconds: 2));
    await tracker.stop();
    await tester.pump(const Duration(minutes: 1));
    await tracker.stop();
    tracker.start(live: true);
    await tester.pump(const Duration(milliseconds: 500));
    await tracker.stop();
    expect(saved, [(true, 10), (true, 6), (false, 2), (true, 1)]);
  });
}
