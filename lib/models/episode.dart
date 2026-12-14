class Episode {
  static final RegExp _datePattern = RegExp(r'\[(\d{4})\.(\d{2})\.(\d{2})\]');

  static final RegExp _compactDate =
      RegExp(r'^(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})(\d{2})-');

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

  late final _stamp = _parseStamp(_compactDate.firstMatch(name)) ??
      _parseStamp(_datePattern.firstMatch(name));

  /// Only compact filenames include a recording time. Older dates have no zone or time.
  String? get recordingTime {
    final match = _stamp?.match;
    if (match == null || match.pattern != _compactDate) return null;
    if (int.parse(match[4]!) > 23 ||
        int.parse(match[5]!) > 59 ||
        int.parse(match[6]!) > 59) {
      return null;
    }
    return '${match.group(4)}:${match.group(5)}';
  }

  late final String displayName = _computeDisplayName();
  DateTime? get date => _stamp?.date;
  late final String title = _computeTitle();
  late final String? dateLabel = _computeDateLabel();

  String _computeDisplayName() {
    final match = _stamp?.match;
    if (match != null) {
      final dateStr = '${match.group(1)}.${match.group(2)}.${match.group(3)}';
      final stripped = name.replaceFirst(match.group(0)!, '').trim();
      return stripped.isEmpty ? name : '$dateStr - $stripped';
    }
    return name;
  }

  static ({DateTime date, RegExpMatch match})? _parseStamp(RegExpMatch? match) {
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      final parsed = DateTime(year, month, day);
      if (year > 0 &&
          parsed.year == year &&
          parsed.month == month &&
          parsed.day == day) {
        return (date: parsed, match: match);
      }
    }
    return null;
  }

  /// The episode name without its validated date stamp.
  String _computeTitle() {
    final match = _stamp?.match;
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

  static int newestFirst(Episode a, Episode b) => _byDate(a, b, true);
  static int oldestFirst(Episode a, Episode b) => _byDate(a, b, false);

  static int _byDate(Episode a, Episode b, bool descending) {
    final left = a.date;
    final right = b.date;
    if (left == null && right != null) return 1;
    if (left != null && right == null) return -1;
    if (left != null && right != null) {
      final order = left.compareTo(right);
      if (order != 0) return descending ? -order : order;
    }
    final order = a.name.compareTo(b.name);
    if (order != 0) return descending ? -order : order;
    return a.id.compareTo(b.id);
  }

  static int byTitle(Episode a, Episode b) {
    final order = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    return order == 0 ? newestFirst(a, b) : order;
  }

  static final _archiveHttp = RegExp(
    r'^http://archives\.bassdrivearchive\.com/',
    caseSensitive: false,
  );

  // Keep the exact path and query escapes used by the original encoded ID.
  static String normalizeStreamUrl(String url) =>
      _archiveHttp.hasMatch(url) ? 'https${url.substring(4)}' : url;

  String get streamUrl => normalizeStreamUrl(encodedUrl);
  String get id => encodedUrl;
}
