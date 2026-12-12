import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'nostr_sync_codec.dart';

typedef NostrEvent = Map<String, dynamic>;

class NostrSyncRelay {
  const NostrSyncRelay(this.uri);

  final Uri uri;
  String get id => uri.toString();

  static final defaults = [
    NostrSyncRelay(Uri.parse('wss://nostr.mom')),
    NostrSyncRelay(Uri.parse('wss://nos.lol')),
    NostrSyncRelay(Uri.parse('wss://relay.ditto.pub')),
  ];

  Future<List<NostrEvent>> read(NostrSyncCodec codec, {int? sinceSeconds}) =>
      _withSocket((send, messages) async {
        const pageSize = 100;
        var sequence = 0;
        var authenticated = false;
        Future<List<NostrEvent>> page(
            {int? until, int? since, String? bucket}) async {
          var subscription = 'bassdrive-${sequence++}';
          List<Object?> request() => [
                'REQ',
                subscription,
                {
                  'authors': [codec.publicKey],
                  'kinds': [NostrSyncCodec.kind],
                  '#t': [bucket ?? NostrSyncCodec.namespace],
                  'limit': pageSize,
                  if (since != null) 'since': since,
                  if (until != null) 'until': until,
                },
              ];
          send(request());
          final events = <NostrEvent>[];
          while (await messages.moveNext()) {
            final message = messages.current;
            if (message.first == 'AUTH' && !authenticated) {
              await _authenticate(codec, message, send, messages);
              authenticated = true;
              send(['CLOSE', subscription]);
              subscription = 'bassdrive-${sequence++}';
              send(request());
              continue;
            }
            if (message[1] != subscription) continue;
            switch (message.first) {
              case 'EVENT':
                if (message.length > 2 && message[2] is NostrEvent) {
                  events.add(message[2] as NostrEvent);
                }
              case 'EOSE':
                send(['CLOSE', subscription]);
                return events;
              case 'CLOSED':
                if (authenticated ||
                    message.length < 3 ||
                    !message[2].toString().startsWith('auth-required:')) {
                  throw StateError('Relay rejected the subscription');
                }
            }
          }
          throw StateError('Relay disconnected before sending stored events');
        }

        final all = <NostrEvent>[];
        int? until;
        while (true) {
          final events = await page(until: until, since: sinceSeconds);
          if (events.length < pageSize) return all..addAll(events);

          final oldest = events
              .map((event) => event['created_at'] as int)
              .reduce((a, b) => a < b ? a : b);
          if (until != null && oldest > until) {
            throw StateError(
                'Relay returned events outside the requested range');
          }
          all.addAll(events.where((event) => event['created_at'] != oldest));
          // A full page can cut through events with the same timestamp.
          final boundary = await page(since: oldest, until: oldest);
          if (boundary.length < pageSize) {
            all.addAll(boundary);
          } else {
            for (final digit in '0123456789abcdef'.split('')) {
              final bucket = await page(
                since: oldest,
                until: oldest,
                bucket: NostrSyncCodec.bucketTag(digit),
              );
              if (bucket.length >= pageSize) {
                throw StateError('Relay returned an incomplete sync page');
              }
              all.addAll(bucket);
            }
          }
          if (oldest <= (sinceSeconds ?? 0)) return all;
          until = oldest - 1;
        }
      });

  Future<void> publish(
    NostrSyncCodec codec,
    Iterable<NostrEvent> events, {
    required void Function(String) onAccepted,
  }) =>
      _withSocket((send, messages) async {
        var authenticated = false;
        // Limit in-flight writes so larger libraries do not flood the relay.
        for (final event in events) {
          final id = event['id'];
          final request = ['EVENT', event];
          send(request);
          while (await messages.moveNext()) {
            final message = messages.current;
            if (message.first == 'AUTH' && !authenticated) {
              await _authenticate(codec, message, send, messages);
              authenticated = true;
              send(request);
              continue;
            }
            if (message.first == 'OK' &&
                message.length > 2 &&
                message[1] == id) {
              if (message[2] == true) {
                onAccepted(id as String);
                break;
              }
              if (!authenticated &&
                  message.length > 3 &&
                  message[3].toString().startsWith('auth-required:')) {
                continue;
              }
              // Keep going if a relay rejects one record.
              break;
            }
          }
        }
      });

  Future<void> _authenticate(
    NostrSyncCodec codec,
    List<dynamic> message,
    void Function(List<Object?>) send,
    StreamIterator<List<dynamic>> messages,
  ) async {
    final event = codec.authenticate(uri, message[1] as String);
    send(['AUTH', event]);
    while (await messages.moveNext()) {
      final response = messages.current;
      if (response.first == 'OK' &&
          response.length > 2 &&
          response[1] == event['id']) {
        if (response[2] == true) return;
        break;
      }
    }
    throw StateError('Relay denied authentication');
  }

  Future<T> _withSocket<T>(
    Future<T> Function(
      void Function(List<Object?>) send,
      StreamIterator<List<dynamic>> messages,
    ) run,
  ) async {
    final channel = WebSocketChannel.connect(uri);
    final messages = StreamIterator(
      channel.stream
          .where((frame) => frame is String)
          .map((frame) => jsonDecode(frame as String))
          .where((decoded) => decoded is List<dynamic> && decoded.length >= 2)
          .cast<List<dynamic>>(),
    );
    try {
      await channel.ready.timeout(const Duration(seconds: 6));
      return await run(
        (request) => channel.sink.add(jsonEncode(request)),
        messages,
      ).timeout(const Duration(seconds: 20));
    } finally {
      unawaited(
          channel.sink.close().then<void>((_) {}, onError: (Object _) {}));
      await messages.cancel();
    }
  }
}
