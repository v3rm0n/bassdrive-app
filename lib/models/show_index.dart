import 'archive_day.dart';
import 'broadcast_schedule.dart';
import 'episode.dart';
import 'show.dart';

/// One show can have recordings on multiple archive days.
class ShowIndex {
  final shows = <String, Show>{};
  final days = <String, Set<String>>{};
  final episodes = <String, Episode>{};

  late final scheduleShows = ScheduleShowIndex(shows.values);

  // Computed only when the cross-day feed is opened.
  late final List<Episode> latest = episodes.values.toList()
    ..sort(Episode.newestFirst);

  ShowIndex(Map<String, ArchiveDay> archive) {
    final grouped = <String, Map<String, Episode>>{};
    for (final entry in archive.entries) {
      for (final show in entry.value.shows) {
        (days[show.id] ??= <String>{}).add(entry.key);
        final recordings = grouped[show.id] ??= {};
        for (final episode in show.episodes) {
          recordings[episode.id] = episode;
          episodes[episode.id] = episode;
        }
      }
    }
    for (final entry in grouped.entries) {
      shows[entry.key] = Show(
        name: entry.key,
        episodes: entry.value.values.toList()..sort(Episode.newestFirst),
      );
    }
  }

  Show resolve(Show fallback) {
    final show = shows[fallback.id];
    if (show == null) return fallback;
    final missing = fallback.episodes.where((e) => !episodes.containsKey(e.id));
    if (missing.isEmpty) return show;
    return Show(
      name: show.name,
      episodes: [...show.episodes, ...missing]..sort(Episode.newestFirst),
    );
  }
}
