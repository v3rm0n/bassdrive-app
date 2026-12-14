import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/models/show_index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('multi-day lookup deduplicates overlaps and retains source days', () {
    const name = 'Miles Ahead Radio - Will Miles';
    final episodes = List.generate(
        61,
        (i) => Episode(
              name: 'Mix $i',
              show: name,
              url: 'mix/$i',
              encodedUrl: 'mix/$i',
            ));
    final index = ShowIndex({
      'Friday': ArchiveDay(day: 'Friday', shows: [
        Show(name: name, episodes: episodes.take(47).toList()),
      ]),
      'Saturday': ArchiveDay(day: 'Saturday', shows: [
        Show(name: name, episodes: episodes.skip(46).toList()),
      ]),
    });
    expect(index.days[name], {'Friday', 'Saturday'});
    expect(index.shows[name]!.episodes, hasLength(61));
    expect(index.shows[name]!.episodes.toSet(), episodes.toSet());
  });

  test('calendar dates precede undated audio with deterministic ties', () {
    final show = Show.fromJson({
      'name': 'Show',
      'episodes': [
        for (final name in [
          'Undated',
          '[2025.02.29] Invalid',
          '20261301-100000-Invalid',
          '[2024.02.29] Alpha',
          '20261211-220110-Zulu',
        ])
          {'name': name, 'show': 'Show', 'url': name, 'encodedUrl': name},
      ],
    });
    final episodes = show.episodes;
    expect(episodes, hasLength(5));
    expect(episodes.first.date, DateTime(2026, 12, 11));
    expect(episodes.first.title, 'Zulu');
    expect(episodes.first.id, '20261211-220110-Zulu');
    expect(episodes[1].date, DateTime(2024, 2, 29));
    expect(episodes.skip(2).map((e) => e.date), everyElement(isNull));
    expect((episodes.toList()..sort(Episode.oldestFirst)).first.title, 'Alpha');
    final titles = episodes.take(2).toList()..sort(Episode.byTitle);
    expect(titles.map((e) => e.title), ['Alpha', 'Zulu']);
    final tie = Episode.fromJson({...titles.first.toJson(), 'encodedUrl': 'z'});
    expect(Episode.newestFirst(titles.first, tie), lessThan(0));
  });

  test('a valid compact prefix wins over bracketed dates in the title', () {
    final episode = Episode(
        name: '20261211-123456-Rewind [2024.02.30]',
        show: 'Rewind',
        url: 'mix',
        encodedUrl: 'mix');
    expect(episode.date, DateTime(2026, 12, 11));
    expect(episode.title, 'Rewind [2024.02.30]');
    expect(episode.recordingTime, '12:34');
    final invalid = Episode.fromJson(
        {...episode.toJson(), 'name': '20261211-256100-Rewind'});
    expect(invalid.date, episode.date);
    expect(invalid.recordingTime, isNull);
    expect(
        Episode.fromJson({...episode.toJson(), 'name': '[2026.12.11] Rewind'})
            .recordingTime,
        isNull);
  });

  test('archive HTTPS upgrade matches the whole host regardless of case', () {
    const path = '/a%2fb%20c?key=A%3Db#part';
    expect(
        Episode.normalizeStreamUrl('HTTP://Archives.Bassdrivearchive.com$path'),
        'https://Archives.Bassdrivearchive.com$path');
    for (final host in [
      'archives.bassdrivearchive.com.example.com',
      'other.example.com'
    ]) {
      final url = 'http://$host$path';
      expect(Episode.normalizeStreamUrl(url), url);
    }
  });

  test('archive shows skip folders and text files but keep extensionless audio',
      () {
    final filenames = ['2006/', 'test.txt', 'Mix.mp3', 'Extensionless mix'];
    final show = Show.fromJson({
      'name': 'Show',
      'episodes': [
        for (final filename in filenames)
          {
            'name': filename,
            'show': 'Show',
            'url': 'http://archives.bassdrivearchive.com/Show/$filename',
            'encodedUrl':
                'http://archives.bassdrivearchive.com/Show/${Uri.encodeFull(filename)}',
          },
      ],
    });

    expect(
      show.episodes.map((episode) => episode.name),
      ['Mix.mp3', 'Extensionless mix'],
    );
  });
}
