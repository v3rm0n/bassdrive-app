import 'episode.dart';

class Show {
  final String name;
  final List<Episode> episodes;

  Show({required this.name, required this.episodes});

  static bool _isAudioUrl(String encodedUrl) {
    var end = encodedUrl.length;
    final queryIndex = encodedUrl.indexOf('?');
    if (queryIndex != -1 && queryIndex < end) end = queryIndex;
    final fragmentIndex = encodedUrl.indexOf('#');
    if (fragmentIndex != -1 && fragmentIndex < end) end = fragmentIndex;
    if (end == 0) return true;
    if (encodedUrl.codeUnitAt(end - 1) == 0x2F /* / */) return false;
    if (end >= 4) {
      final tail = encodedUrl.substring(end - 4, end).toLowerCase();
      if (tail == '.txt') return false;
    }
    return true;
  }

  factory Show.fromJson(Map<String, dynamic> json, {bool normalize = true}) {
    final episodesList = (json['episodes'] as List)
        .map((e) => Episode.fromJson(e as Map<String, dynamic>))
        .toList();

    if (normalize) {
      episodesList.removeWhere((episode) => !_isAudioUrl(episode.encodedUrl));
      episodesList.sort((a, b) {
        final dateA = a.date;
        final dateB = b.date;
        if (dateA != null && dateB != null) {
          return dateB.compareTo(dateA);
        }
        return b.name.compareTo(a.name);
      });
    }

    return Show(name: json['name'] as String, episodes: episodesList);
  }

  Map<String, dynamic> toJson() {
    return {'name': name, 'episodes': episodes.map((e) => e.toJson()).toList()};
  }

  String get id => name;
}
