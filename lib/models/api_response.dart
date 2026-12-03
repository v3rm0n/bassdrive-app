import 'archive_day.dart';
import 'scheduled_show.dart';

class ApiResponse {
  final String live;
  final Map<String, ArchiveDay> archive;
  final DateTime? updated;
  final List<ScheduledShow> schedule;

  ApiResponse({
    required this.live,
    required this.archive,
    this.updated,
    this.schedule = const [],
  });

  /// Restores saved order unless decoding a raw network response.
  factory ApiResponse.fromJson(
    Map<String, dynamic> json, {
    bool normalizeArchive = false,
  }) {
    final archiveData = json['archive'] as Map<String, dynamic>;
    final archiveMap = <String, ArchiveDay>{};

    final dayOrder = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    final days = normalizeArchive
        ? dayOrder.where(archiveData.containsKey)
        : archiveData.keys;
    for (final day in days) {
      archiveMap[day] = ArchiveDay.fromJson(
        day,
        archiveData[day] as Map<String, dynamic>,
        normalize: normalizeArchive,
      );
    }

    DateTime? updated;
    if (json['updated'] != null) {
      updated = DateTime.tryParse(json['updated'] as String);
    }

    final scheduleData = json['schedule'];
    final schedule = <ScheduledShow>[
      if (scheduleData is List)
        ...scheduleData.map(ScheduledShow.tryParse).nonNulls,
    ]..sort((a, b) => a.start.compareTo(b.start));

    return ApiResponse(
      live: json['live'] as String,
      archive: archiveMap,
      updated: updated,
      schedule: List.unmodifiable(schedule),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'live': live,
      'archive': archive.map((key, value) => MapEntry(key, value.toJson())),
      if (updated != null) 'updated': updated!.toIso8601String(),
      if (schedule.isNotEmpty)
        'schedule': schedule.map((show) => show.toJson()).toList(),
    };
  }

  List<String> get days => archive.keys.toList();
}
