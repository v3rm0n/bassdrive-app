import 'dart:convert';
import 'dart:math';

import 'package:bip340/bip340.dart' as schnorr;
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

import 'sync_record.dart';

final _random = Random.secure();

List<int> _randomBytes(int length) =>
    List.generate(length, (_) => _random.nextInt(256));

String _hex(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

String newSyncDeviceId() => _hex(_randomBytes(16));

// The BIP-39 English list is used as a vocabulary. The three-word format
// and its key derivation belong to Bassdrive.
Future<List<String>> _words() async =>
    (await rootBundle.loadString('assets/sync/english.txt')).trim().split('\n');

Future<String> generateSyncPhrase() async {
  final words = await _words();
  return List.generate(3, (_) => words[_random.nextInt(words.length)])
      .join(' ');
}

class NostrSyncCodec {
  NostrSyncCodec._(this._privateKey, this._encryptionKey, this._addressKey)
      : publicKey = schnorr.getPublicKey(_privateKey);

  static const kind = 30078;
  static const namespace = 'bassdrive-sync';
  static String bucketTag(String hexDigit) => '$namespace-$hexDigit';
  static const _schemaVersion = 1;
  static final _cipher = AesGcm.with256bits();

  static String normalizePhrase(String phrase) =>
      phrase.trim().toLowerCase().split(RegExp(r'\s+')).join(' ');

  static Future<NostrSyncCodec> fromPhrase(String phrase) async {
    final normalized = normalizePhrase(phrase);
    final input = normalized.split(' ');
    final words = (await _words()).toSet();
    if (input.length != 3 || input.any((word) => !words.contains(word))) {
      throw const FormatException(
          'Enter the three words shown on your other device.');
    }

    return _derive(normalized);
  }

  // Keep devices linked by an earlier release syncing until they switch.
  static Future<NostrSyncCodec> fromStoredPhrase(String phrase) async {
    if (!phrase.startsWith('bd2-')) return fromPhrase(phrase);
    final raw = phrase.substring(4).replaceAll('-', '');
    if (!RegExp(r'^bd2-([0-9a-f]{8}-){4}[0-9a-f]{8}$').hasMatch(phrase) ||
        !hash.sha256
            .convert(utf8.encode(raw.substring(0, 32)))
            .toString()
            .startsWith(raw.substring(32))) {
      throw const FormatException('Invalid stored sync key.');
    }
    return _derive(phrase);
  }

  static Future<NostrSyncCodec> _derive(String normalized) async {
    final root = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 210000,
      bits: 256,
    ).deriveKey(
      secretKey: SecretKey(utf8.encode(normalized)),
      nonce: utf8.encode('io.maido.bassdrive/sync/phrase/v1'),
    );
    final key = await root.extractBytes();
    List<int> derive(String label) =>
        hash.Hmac(hash.sha256, key).convert(utf8.encode(label)).bytes;

    final candidate = BigInt.parse(_hex(derive('signing')), radix: 16);
    final order = BigInt.parse(
      'fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141',
      radix: 16,
    );
    final scalar = (candidate % (order - BigInt.one)) + BigInt.one;
    return NostrSyncCodec._(
      scalar.toRadixString(16).padLeft(64, '0'),
      SecretKey(derive('encryption')),
      derive('address'),
    );
  }

  final String _privateKey;
  final SecretKey _encryptionKey;
  final List<int> _addressKey;
  final String publicKey;

  String _address(SyncRecord record) => hash.Hmac(hash.sha256, _addressKey)
      .convert(utf8.encode(jsonEncode([record.device, record.key])))
      .toString();

  String _eventId(
          int time, int eventKind, List<dynamic> tags, String content) =>
      hash.sha256
          .convert(utf8.encode(jsonEncode([
            0,
            publicKey,
            time,
            eventKind,
            tags,
            content,
          ])))
          .toString();

  Map<String, dynamic> _sign(
    int time,
    int eventKind,
    List<List<String>> tags,
    String content,
  ) {
    final id = _eventId(time, eventKind, tags, content);
    return {
      'id': id,
      'pubkey': publicKey,
      'created_at': time,
      'kind': eventKind,
      'tags': tags,
      'content': content,
      'sig': schnorr.sign(_privateKey, id, _hex(_randomBytes(32))),
    };
  }

  Map<String, dynamic> authenticate(Uri relay, String challenge) => _sign(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        22242,
        [
          ['relay', relay.toString()],
          ['challenge', challenge]
        ],
        '',
      );

  Future<Map<String, dynamic>> encode(SyncRecord record) async {
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode({'version': _schemaVersion, ...record.toJson()})),
      secretKey: _encryptionKey,
    );
    final address = _address(record);
    return _sign(
      record.eventSeconds,
      kind,
      [
        ['d', address],
        ['t', namespace],
        ['t', bucketTag(address[0])],
      ],
      base64Encode(box.concatenation()),
    );
  }

  Future<SyncRecord?> decode(Map<String, dynamic> event) async {
    try {
      if (event['pubkey'] != publicKey || event['kind'] != kind) return null;
      final time = event['created_at'] as int;
      final tags = event['tags'] as List<dynamic>;
      final content = event['content'] as String;
      final id = _eventId(time, kind, tags, content);
      if (event['id'] != id ||
          !schnorr.verify(publicKey, id, event['sig'] as String)) {
        return null;
      }
      final box = SecretBox.fromConcatenation(
        base64Decode(content),
        nonceLength: _cipher.nonceLength,
        macLength: _cipher.macAlgorithm.macLength,
      );
      final payload = jsonDecode(utf8.decode(
        await _cipher.decrypt(box, secretKey: _encryptionKey),
      )) as Map<String, dynamic>;
      if (payload['version'] != _schemaVersion) {
        throw const UnsupportedSyncVersion();
      }
      final record = SyncRecord.fromJson(payload);
      if (record.eventSeconds != time ||
          !tags.any((tag) =>
              tag is List &&
              tag.length == 2 &&
              tag[0] == 'd' &&
              tag[1] == _address(record))) {
        return null;
      }
      return record;
    } on UnsupportedSyncVersion {
      rethrow;
    } catch (_) {
      return null;
    }
  }
}

class UnsupportedSyncVersion implements Exception {
  const UnsupportedSyncVersion();
}
