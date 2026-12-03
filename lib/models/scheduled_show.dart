class ScheduledShow {
  const ScheduledShow({
    required this.name,
    required this.start,
    required this.end,
    this.location,
    this.url,
  });

  final String name;
  final DateTime start;
  final DateTime end;
  final String? location;
  final String? url;

  static ScheduledShow? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;

    final name = _readText(json['name']);
    final start = DateTime.tryParse(_readText(json['start']) ?? '');
    final end = DateTime.tryParse(_readText(json['end']) ?? '');
    if (name == null || start == null || end == null || !end.isAfter(start)) {
      return null;
    }

    return ScheduledShow(
      name: name,
      start: start,
      end: end,
      location: _readText(json['location']),
      url: _readText(json['url']),
    );
  }

  static String? _readText(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'start': start.toUtc().toIso8601String(),
    'end': end.toUtc().toIso8601String(),
    if (location != null) 'location': location,
    if (url != null) 'url': url,
  };
}
