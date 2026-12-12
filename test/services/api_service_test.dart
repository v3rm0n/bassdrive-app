import 'dart:convert';
import 'dart:typed_data';

import 'package:bassdrive_radio/services/api_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<String> requestedUrls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestedUrls.add(options.uri.toString());
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

void main() {
  test('fetchArchive exposes the manifest before optional schedule loading',
      () async {
    final adapter = _StubAdapter((options) {
      switch (options.uri.toString()) {
        case 'https://bd.maido.io/v2/api.json':
          return _jsonResponse({
            'live': 'https://bassdrive.radioca.st/stream',
            'archive': {
              'Friday': '/v2/archive/friday.json',
              'Monday': '/v2/archive/monday.json',
            },
            'schedule': '/v2/schedule.json',
            'updated': '2026-12-03T05:47:56.740035Z',
          });
        case 'https://bd.maido.io/v2/schedule.json':
          return _jsonResponse([
            {
              'name': 'Trainspotting Sessions',
              'location': 'London, UK',
              'start': '2026-12-03T13:00:00.000Z',
              'end': '2026-12-03T15:00:00.000Z',
            },
          ]);
        default:
          return _jsonResponse({'error': 'not found'}, statusCode: 404);
      }
    });

    final dio = Dio()..httpClientAdapter = adapter;
    final api = ApiService(dio: dio);

    final response = await api.fetchArchive();

    expect(adapter.requestedUrls, [ApiService.baseUrl]);
    expect(response.schedule, isEmpty);
    final slots = await api.fetchSchedule(response.scheduleUrl!);
    expect(adapter.requestedUrls, [
      'https://bd.maido.io/v2/api.json',
      'https://bd.maido.io/v2/schedule.json',
    ]);
    expect(response.live, 'https://bassdrive.radioca.st/stream');
    expect(response.archive, isEmpty);
    expect(response.days, ['Monday', 'Friday']);
    expect(
      response.archiveDayUrls['Monday'],
      'https://bd.maido.io/v2/archive/monday.json',
    );
    expect(slots.map((s) => s.name), ['Trainspotting Sessions']);
  });

  test('fetchArchiveDay fetches and normalizes a single day archive', () async {
    final adapter = _StubAdapter((options) {
      expect(
        options.uri.toString(),
        'https://bd.maido.io/v2/archive/monday.json',
      );
      return _jsonResponse({
        'shows': [
          {
            'name': 'Zulu Show',
            'episodes': [
              {
                'name': '[2026.01.01] Older',
                'show': 'Zulu Show',
                'url': 'https://example.com/older.mp3',
                'encodedUrl': 'https://example.com/older.mp3',
              },
              {
                'name': 'tracklist.txt',
                'show': 'Zulu Show',
                'url': 'https://example.com/tracklist.txt',
                'encodedUrl': 'https://example.com/tracklist.txt',
              },
              {
                'name': '[2026.02.01] Newer',
                'show': 'Zulu Show',
                'url': 'https://example.com/newer.mp3',
                'encodedUrl': 'https://example.com/newer.mp3',
              },
            ],
          },
          {'name': 'Alpha Show', 'episodes': []},
        ],
      });
    });

    final dio = Dio()..httpClientAdapter = adapter;
    final api = ApiService(dio: dio);

    final day = await api.fetchArchiveDay(
      'Monday',
      'https://bd.maido.io/v2/archive/monday.json',
    );

    expect(day.day, 'Monday');
    expect(day.shows.map((s) => s.name), ['Alpha Show', 'Zulu Show']);
    expect(
      day.shows.last.episodes.map((e) => e.name),
      ['[2026.02.01] Newer', '[2026.01.01] Older'],
    );
  });

  test('fetchArchive succeeds with empty schedule if schedule endpoint fails',
      () async {
    final adapter = _StubAdapter((options) {
      if (options.uri.toString() == 'https://bd.maido.io/v2/api.json') {
        return _jsonResponse({
          'live': 'https://bassdrive.radioca.st/stream',
          'archive': {'Monday': '/v2/archive/monday.json'},
          'schedule': '/v2/schedule.json',
          'updated': '2026-12-03T05:47:56.740035Z',
        });
      }
      return _jsonResponse({'error': 'server error'}, statusCode: 500);
    });

    final dio = Dio()..httpClientAdapter = adapter;
    final api = ApiService(dio: dio);

    final response = await api.fetchArchive();
    expect(response.live, 'https://bassdrive.radioca.st/stream');
    expect(response.schedule, isEmpty);
    expect(response.days, ['Monday']);
    await expectLater(
        api.fetchSchedule(response.scheduleUrl!), throwsException);
  });
}
