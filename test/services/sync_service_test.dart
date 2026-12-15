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

  test('marking unplayed removes the checkpoint and completion on both devices',
      () async {
    await storage.linkSync('test', []);
    await storage.saveProgress(ListeningProgress(
      episodeId: 'mix',
      episodeName: 'Mix',
      showName: 'Show',
      position: const Duration(minutes: 59),
      lastPlayed: DateTime.now(),
    ));
    await storage.markEpisodeCompleted('mix');
    final original = storage.syncState!.records.values.toList();
    await storage.markEpisodeUnplayed('mix');
    await storage.initialize();
    expect(await storage.getProgress('mix'), isNull);
    final changes = storage.syncState!.records;
    for (final key in ['completed:mix', 'progress:mix']) {
      expect(changes[key]!.value, isNull);
      expect(storage.syncState!.pending, contains(key));
    }

    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    await storage.linkSync('test', original);
    expect((await storage.getProgress('mix'))!.isCompleted, isTrue);
    await storage.mergeSync(storage.syncState!.device,
        {'relay': changes.values.toList()}, {'relay'});
    expect(await storage.getProgress('mix'), isNull);
    expect(await storage.isEpisodeCompleted('mix'), isFalse);
  });

  test('three words recreate the same signing and encryption keys', () async {
    final words = await generateSyncPhrase();
    expect(words.split(' '), hasLength(3));
    await expectLater(
        NostrSyncCodec.fromPhrase('$words able'), throwsFormatException);
    await expectLater(
        NostrSyncCodec.fromPhrase('${words}0'), throwsFormatException);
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
    final cursors = <int?>[];
    var now = DateTime.now().add(const Duration(minutes: 1));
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
            cursors.add(filter['since'] as int?);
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
    final sync = AppSyncService(storage, relays: [relay], now: () => now);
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
    expect(cursors.last, isNull);
    await sync.syncNow();
    expect(cursors.last, now.millisecondsSinceEpoch ~/ 1000 - 120);
    now = now.add(const Duration(hours: 1));
    await sync.syncNow();
    expect(cursors.last, isNull);

    SharedPreferences.setMockInitialValues({});
    await storage.initialize();
    await storage.addToFavourites('episode-b');
    await sync.restore(phrase.toUpperCase().replaceAll(' ', '  '));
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
    await sync.restore(phrase.toUpperCase().replaceAll(' ', '  '));
    expect(await storage.getFavouriteIds(), {'episode-b'});
    expect(await storage.getFollowedShowIds(), {'show-a'});
    expect(await storage.getProgress('episode-a'), isNull);
  });

  test(
      'switching a linked code to words preserves records and queues them for upload',
      () async {
    const code = 'bd2-00000000-00000000-00000000-00000000-84e0c0ea';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'nostr_sync_v1',
        jsonEncode({
          'device': newSyncDeviceId(),
          'phrase': code,
          'records': [],
          'pending': {},
        }));
    await storage.initialize();
    expect(prefs.getString('nostr_sync_v1'), isNot(contains(code)));
    await storage.addToFavourites('a');
    await storage.followShow('show');
    await storage.markEpisodeCompleted('a');
    await storage.saveProgress(ListeningProgress(
        episodeId: 'b',
        episodeName: 'B',
        showName: 'Show',
        position: const Duration(minutes: 3),
        lastPlayed: DateTime.now()));
    await storage.initialize();
    final old = storage.syncState!;
    final sync = AppSyncService(storage, relays: []);
    addTearDown(sync.dispose);
    expect(sync.usesRecoveryCode, isTrue);
    await sync.switchToWords();
    expect(sync.usesRecoveryCode, isFalse);
    await storage.initialize();
    final next = storage.syncState!;
    expect(next.phrase.split(' '), hasLength(3));
    expect(next.device, isNot(old.device));
    expect(
        next.pending.keys,
        unorderedEquals(
            ['favourite:a', 'followedShow:show', 'completed:a', 'progress:b']));
    expect(prefs.getString('nostr_sync_v1'), isNot(contains(next.phrase)));
    final event = await (await NostrSyncCodec.fromPhrase(next.phrase))
        .encode(next.records['progress:b']!);
    expect(await (await NostrSyncCodec.fromStoredPhrase(code)).decode(event),
        isNull);
    await sync.disconnect();
    await expectLater(sync.restore(code), throwsFormatException);
    await storage.initialize();
    expect(storage.syncState, isNull);
    expect(
        (await storage.getProgress('b'))?.position, const Duration(minutes: 3));
  });

  test(
      'partial upload, interrupted checkpoint, stale acknowledgement and reset',
      () async {
    await storage.linkSync(await generateSyncPhrase(), []);
    final device = storage.syncState!.device;
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString('nostr_sync_v1');
    Future<void> save(int seconds) => storage.saveProgress(ListeningProgress(
        episodeId: 'a',
        episodeName: 'a',
        showName: 'show',
        position: Duration(seconds: seconds),
        lastPlayed: DateTime.now()));
    await save(5);
    expect(prefs.getString('nostr_sync_v1'), before);
    await storage.initialize();
    final first = storage.syncState!.records['progress:a']!;
    await storage.acknowledgeSync(device, {
      'one': [first]
    }, {
      'one',
      'two'
    });
    await storage.initialize();
    expect(storage.syncState!.pending[first.key], {'one'});
    await save(10);
    await storage.acknowledgeSync(device, {
      'two': [first]
    }, {
      'one',
      'two'
    });
    await storage.initialize();
    expect(storage.syncState!.pending[first.key], isEmpty);
    expect((await storage.getProgress('a'))!.position,
        const Duration(seconds: 10));
    await storage.clearAllProgress();
    await storage.mergeSync(device, {
      'one': [first]
    }, {
      'one',
      'two'
    });
    await storage.initialize();
    expect(storage.syncState!.records, isNot(contains(first.key)));
    expect(await storage.getProgress('a'), isNull);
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
