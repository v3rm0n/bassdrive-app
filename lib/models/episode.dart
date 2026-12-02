class Episode {
  static final RegExp _datePattern = RegExp(r'\[(\d{4})\.(\d{2})\.(\d{2})\]');

  final String name;
  final String show;
  final String url;
  final String encodedUrl;

  Episode({
    required this.name,
    required this.show,
    required this.url,
    required this.encodedUrl,
  });

  factory Episode.fromJson(Map<String, dynamic> json) {
    return Episode(
      name: json['name'] as String,
      show: json['show'] as String,
      url: json['url'] as String,
      encodedUrl: json['encodedUrl'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'show': show, 'url': url, 'encodedUrl': encodedUrl};
  }

  late final RegExpMatch? _dateMatch = _datePattern.firstMatch(name);

  late final String displayName = _computeDisplayName();
  late final DateTime? date = _computeDate();
  late final String title = _computeTitle();
  late final String? dateLabel = _computeDateLabel();

  String _computeDisplayName() {
    final match = _dateMatch;
    if (match != null) {
      final dateStr = '${match.group(1)}.${match.group(2)}.${match.group(3)}';
      final stripped = name.replaceFirst(match.group(0)!, '').trim();
      return stripped.isEmpty ? name : '$dateStr - $stripped';
    }
    return name;
  }

  DateTime? _computeDate() {
    final match = _dateMatch;
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      return DateTime(year, month, day);
    }
    return null;
  }

  /// The episode name without its leading `[yyyy.mm.dd]` date stamp.
  String _computeTitle() {
    final match = _dateMatch;
    if (match == null) return name;
    final stripped = name.replaceFirst(match.group(0)!, '').trim();
    return stripped.isEmpty ? name : stripped;
  }

  /// Broadcast date written out, such as "10 February 2026".
  String? _computeDateLabel() {
    final d = date;
    if (d == null) return null;
    return '${d.day} ${monthNames[d.month - 1]} ${d.year}';
  }

  static const monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String get id => encodedUrl;
}
