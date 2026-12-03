import 'dart:convert';
import 'dart:io';

import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/services/sync/app_sync_service.dart';
import 'package:bassdrive_radio/services/sync/nostr_sync_codec.dart';
import 'package:bassdrive_radio/services/sync/nostr_sync_relay.dart';
import 'package:bassdrive_radio/services/sync/sync_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = StorageService();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
  });

  test('three words recreate the same signing and encryption keys', () async {
    final words = await generateSyncPhrase();
    expect(words.split(' '), hasLength(3));
    final first = await NostrSyncCodec.fromPhrase(words);
    final second =
        await NostrSyncCodec.fromPhrase('  ${words.toUpperCase()}  ');
    final record = SyncRecord(
      SyncField.favourite,
      'private-episode',
      true,
      123000,
      newSyncDeviceId(),
    );
    final event = await first.encode(record);
    expect(jsonEncode(event), isNot(contains(record.id)));
    expect(second.publicKey, first.publicKey);
    expect((await second.decode(event))?.toJson(), record.toJson());

    final modified = {...event, 'content': 'edited'};
    expect(await second.decode(modified), isNull);
    await expectLater(
        NostrSyncCodec.fromPhrase('one word'), throwsFormatException);
  });

  test('restores from a relay and merges existing data on a fresh install',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final saved = <String, NostrEvent>{};
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      var authenticated = false;
      socket.add(jsonEncode(['AUTH', 'test-challenge']));
      socket.listen((frame) {
        final message = jsonDecode(frame as String) as List<dynamic>;
        switch (message.first) {
          case 'AUTH':
            final event = message[1] as NostrEvent;
            expect(event['kind'], 22242);
            expect(event['tags'],
                contains(equals(['challenge', 'test-challenge'])));
            authenticated = true;
            socket.add(jsonEncode(['OK', event['id'], true, '']));
          case 'REQ':
            if (!authenticated) {
              socket.add(jsonEncode(['CLOSED', message[1], 'auth-required:']));
              return;
            }
            final filter = message[2] as Map<String, dynamic>;
            for (final event in saved.values) {
              if ((filter['authors'] as List).contains(event['pubkey'])) {
                socket.add(jsonEncode(['EVENT', message[1], event]));
              }
            }
            socket.add(jsonEncode(['EOSE', message[1]]));
          case 'EVENT':
            final event = message[1] as NostrEvent;
            if (!authenticated) {
              socket.add(
                  jsonEncode(['OK', event['id'], false, 'auth-required:']));
              return;
            }
            final address = (event['tags'] as List).first[1] as String;
            final old = saved[address];
            expect(event['kind'], NostrSyncCodec.kind);
            if (old == null ||
                (event['created_at'] as int) > (old['created_at'] as int)) {
              saved[address] = event;
            }
            socket.add(jsonEncode(['OK', event['id'], true, '']));
        }
      });
    });

    final relay = NostrSyncRelay(Uri.parse('ws://127.0.0.1:${server.port}'));
    final sync = AppSyncService(storage, relays: [relay]);
    addTearDown(sync.dispose);
    await storage.addToFavourites('episode-a');
    await storage.followShow('show-a');
    await storage.markEpisodeCompleted('episode-a');
    await storage.saveProgress(ListeningProgress(
      episodeId: 'episode-a',
      episodeName: 'Episode A',
      showName: 'Show A',
      position: const Duration(minutes: 20),
      lastPlayed: DateTime.utc(2026, 1, 1),
    ));
    await sync.create();
    final phrase = sync.phrase!;
    await sync.syncNow();
    expect(sync.status, 'Synced');
    expect(saved, hasLength(5));

    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    await storage.addToFavourites('episode-b');
    await sync.restore(phrase);
    expect(await storage.getFavouriteIds(), {'episode-a', 'episode-b'});
    expect(await storage.getFollowedShowIds(), {'show-a'});
    expect(await storage.isEpisodeCompleted('episode-a'), isTrue);
    expect((await storage.getProgress('episode-a'))?.position,
        const Duration(minutes: 20));

    await storage.removeFromFavourites('episode-a');
    await storage.clearAllProgress();
    await sync.syncNow();
    await storage.clearAllAppState();
    expect(sync.phrase, isNull);
    await sync.restore(phrase);
    expect(await storage.getFavouriteIds(), {'episode-b'});
    expect(await storage.getFollowedShowIds(), {'show-a'});
    expect(await storage.getProgress('episode-a'), isNull);
  });

  test('queued offline edits survive restart and reject stale relay records',
      () async {
    await storage.linkSync('one two three', []);
    await storage.addToFavourites('local');
    await storage.removeFromFavourites('local');
    final device = storage.syncState!.device;
    await storage.initialize();

    final tombstone = storage.syncState!.records['favourite:local']!;
    final peer = newSyncDeviceId();
    await storage.mergeSync(device, {
      'relay': [
        SyncRecord(
            SyncField.favourite, 'local', true, tombstone.changedAt - 1, peer),
        SyncRecord(
            SyncField.favourite, 'remote', true, tombstone.changedAt, peer),
      ],
    }, {
      'relay'
    });
    expect(await storage.getFavouriteIds(), {'remote'});
    expect(storage.syncState!.pending, contains('favourite:local'));

    await storage.unlinkSync();
    expect(storage.syncState, isNull);
    expect(await storage.getFavouriteIds(), {'remote'});
  });
}
