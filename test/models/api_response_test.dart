import 'dart:convert';

import 'package:bassdrive_radio/models/api_response.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('archive JSON round trips in saved order with all metadata', () {
    final json = {
      'live': 'https://example.com/live',
      'updated': '2026-03-19T10:15:30.123Z',
      'archive': {
        'Friday': {
          'shows': [
            {
              'name': 'Zulu',
              'episodes': [
                for (final name in ['[2026.03.06] First', '[2026.03.13] Next'])
                  {
                    'name': name,
                    'show': 'Zulu',
                    'url': 'https://example.com/$name.mp3',
                    'encodedUrl':
                        Uri.encodeFull('https://example.com/$name.mp3'),
                  },
              ],
            },
            {'name': 'Alpha', 'episodes': []},
          ],
        },
        'Monday': {'shows': []},
      },
    };

    final response = ApiResponse.fromJson(json);
    expect(ApiResponse.fromJson(response.toJson()).toJson(), json);
    final restored = ApiResponse.fromJson(
      jsonDecode(jsonEncode(response.toJson())) as Map<String, dynamic>,
    );

    expect(restored.toJson(), json);
    expect(restored.days, ['Friday', 'Monday']);
    expect(restored.archive['Friday']!.day, 'Friday');
    expect(restored.updated, DateTime.utc(2026, 3, 19, 10, 15, 30, 123));

    final fromNetwork = ApiResponse.fromJson(json, normalizeArchive: true);
    expect(fromNetwork.days, ['Monday', 'Friday']);
    final shows = fromNetwork.archive['Friday']!.shows;
    expect(shows.map((show) => show.name), ['Alpha', 'Zulu']);
    expect(
      shows.last.episodes.map((episode) => episode.name),
      ['[2026.03.13] Next', '[2026.03.06] First'],
    );
  });
}
