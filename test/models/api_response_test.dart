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
    expect(response.schedule, isEmpty);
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

  test('schedule keeps valid slots in chronological order through caching', () {
    final response = ApiResponse.fromJson({
      'live': 'https://example.com/live',
      'archive': <String, dynamic>{},
      'schedule': [
        {
          'name': 'Later',
          'start': '2026-12-04T06:00:00.000Z',
          'end': '2026-12-04T08:00:00.000Z',
        },
        {'name': 'Missing times'},
        {
          'name': 'Overnight',
          'location': 'London, UK',
          'url': 'https://www.bassdrive.com/radio/overnight',
          'start': '2026-12-03T23:00:00-05:00',
          'end': '2026-12-04T01:00:00-05:00',
        },
        {
          'name': 'Reversed',
          'start': '2026-12-04T12:00:00.000Z',
          'end': '2026-12-04T11:00:00.000Z',
        },
      ],
    });

    final cached = ApiResponse.fromJson(response.toJson());
    expect(cached.schedule.map((show) => show.name), ['Overnight', 'Later']);
    final overnight = cached.schedule.first;
    expect(overnight.start, DateTime.utc(2026, 12, 4, 4));
    expect(overnight.end, DateTime.utc(2026, 12, 4, 6));
    expect(overnight.location, 'London, UK');
    expect(overnight.url, 'https://www.bassdrive.com/radio/overnight');
  });
}
