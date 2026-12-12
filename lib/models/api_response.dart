import 'archive_day.dart';
import 'scheduled_show.dart';

class ApiManifest {
  final String live;
  final Map<String, String> archiveDayUrls;
  final String? scheduleUrl;
  final DateTime? updated;

  const ApiManifest({
    required this.live,
    required this.archiveDayUrls,
    this.scheduleUrl,
    this.updated,
  });

  factory ApiManifest.fromJson(
    Map<String, dynamic> json, {
    required Uri baseUri,
  }) {
    final archiveData = json['archive'] as Map<String, dynamic>? ?? const {};
    final archiveUrls = <String, String>{};

    for (final day in ApiResponse.dayOrder) {
      final rawUrl = archiveData[day];
      if (rawUrl is String && rawUrl.isNotEmpty) {
        archiveUrls[day] = baseUri.resolve(rawUrl).toString();
      }
    }
    for (final entry in archiveData.entries) {
      if (archiveUrls.containsKey(entry.key)) continue;
      final rawUrl = entry.value;
      if (rawUrl is String && rawUrl.isNotEmpty) {
        archiveUrls[entry.key] = baseUri.resolve(rawUrl).toString();
      }
    }

    String? scheduleUrl;
    final rawSchedule = json['schedule'];
    if (rawSchedule is String && rawSchedule.isNotEmpty) {
      scheduleUrl = baseUri.resolve(rawSchedule).toString();
    }

    DateTime? updated;
    if (json['updated'] is String) {
      updated = DateTime.tryParse(json['updated'] as String);
    }

    return ApiManifest(
      live: json['live'] as String,
      archiveDayUrls: Map.unmodifiable(archiveUrls),
      scheduleUrl: scheduleUrl,
      updated: updated,
    );
  }
}

class ApiResponse {
  static const List<String> dayOrder = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  final String live;
  final Map<String, ArchiveDay> archive;
  final Map<String, String> archiveDayUrls;
  final DateTime? updated;
  final List<ScheduledShow> schedule;
  final String? scheduleUrl;

  ApiResponse({
    required this.live,
    required this.archive,
    this.archiveDayUrls = const {},
    this.updated,
    this.schedule = const [],
    this.scheduleUrl,
  });

  static List<ScheduledShow> parseSchedule(Object? scheduleData) {
    final schedule = <ScheduledShow>[
      if (scheduleData is List)
        ...scheduleData.map(ScheduledShow.tryParse).nonNulls,
    ]..sort((a, b) => a.start.compareTo(b.start));
    return List.unmodifiable(schedule);
  }

  /// Restores saved order unless decoding a raw network response.
  factory ApiResponse.fromJson(
    Map<String, dynamic> json, {
    bool normalizeArchive = false,
  }) {
    final archiveData = json['archive'] as Map<String, dynamic>;
    final archiveMap = <String, ArchiveDay>{};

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

    final rawDayUrls = json['archiveDayUrls'];
    final archiveDayUrls = <String, String>{};
    if (rawDayUrls is Map) {
      for (final entry in rawDayUrls.entries) {
        if (entry.key is String && entry.value is String) {
          archiveDayUrls[entry.key as String] = entry.value as String;
        }
      }
    }

    DateTime? updated;
    if (json['updated'] != null) {
      updated = DateTime.tryParse(json['updated'] as String);
    }

    return ApiResponse(
      live: json['live'] as String,
      archive: archiveMap,
      archiveDayUrls: Map.unmodifiable(archiveDayUrls),
      updated: updated,
      schedule: parseSchedule(json['schedule']),
      scheduleUrl: json['scheduleUrl'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'live': live,
      'archive': archive.map((key, value) => MapEntry(key, value.toJson())),
      if (archiveDayUrls.isNotEmpty) 'archiveDayUrls': archiveDayUrls,
      if (updated != null) 'updated': updated!.toIso8601String(),
      if (scheduleUrl != null) 'scheduleUrl': scheduleUrl,
      if (schedule.isNotEmpty)
        'schedule': schedule.map((show) => show.toJson()).toList(),
    };
  }

  List<String> get days => archiveDayUrls.isNotEmpty
      ? archiveDayUrls.keys.toList()
      : archive.keys.toList();

  bool isDayLoaded(String day) => archive.containsKey(day);

  List<String> get unloadedDays => [
        for (final day in archiveDayUrls.keys)
          if (!archive.containsKey(day)) day,
      ];

  bool get hasAllArchiveDays => unloadedDays.isEmpty;

  ApiResponse withSchedule(List<ScheduledShow> slots) => ApiResponse(
        live: live,
        archive: archive,
        archiveDayUrls: archiveDayUrls,
        updated: updated,
        scheduleUrl: scheduleUrl,
        schedule: slots,
      );

  ApiResponse withArchiveDays(Map<String, ArchiveDay> loadedDays) {
    if (loadedDays.isEmpty) return this;
    final merged = <String, ArchiveDay>{...archive, ...loadedDays};
    final ordered = <String, ArchiveDay>{};
    for (final day in days) {
      final value = merged[day];
      if (value != null) ordered[day] = value;
    }
    for (final entry in merged.entries) {
      ordered.putIfAbsent(entry.key, () => entry.value);
    }
    return ApiResponse(
      live: live,
      archive: ordered,
      archiveDayUrls: archiveDayUrls,
      updated: updated,
      schedule: schedule,
      scheduleUrl: scheduleUrl,
    );
  }
}
