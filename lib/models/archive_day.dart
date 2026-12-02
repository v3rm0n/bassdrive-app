import 'show.dart';

class ArchiveDay {
  final String day;
  final List<Show> shows;

  ArchiveDay({required this.day, required this.shows});

  factory ArchiveDay.fromJson(
    String day,
    Map<String, dynamic> json, {
    bool normalize = false,
  }) {
    final showsList = (json['shows'] as List)
        .map((s) =>
            Show.fromJson(s as Map<String, dynamic>, normalize: normalize))
        .toList();

    if (normalize) {
      showsList.sort((a, b) => a.name.compareTo(b.name));
    }

    return ArchiveDay(day: day, shows: showsList);
  }

  Map<String, dynamic> toJson() {
    return {'shows': shows.map((s) => s.toJson()).toList()};
  }

  String get id => day;
}
