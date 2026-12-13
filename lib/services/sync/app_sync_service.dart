import 'dart:async';

import 'package:flutter/widgets.dart';

import '../storage_service.dart';
import 'nostr_sync_codec.dart';
import 'nostr_sync_relay.dart';
import 'sync_record.dart';

class AppSyncService extends ChangeNotifier with WidgetsBindingObserver {
  AppSyncService(this._storage,
      {List<NostrSyncRelay>? relays, this.now = DateTime.now})
      : _relays = relays ?? NostrSyncRelay.defaults;

  static final instance = AppSyncService(StorageService());

  final DateTime Function() now;
  final StorageService _storage;
  final List<NostrSyncRelay> _relays;
  Set<String> get _relayIds => {for (final relay in _relays) relay.id};

  final _reads = <String, ({int last, int full})>{};
  bool _flushRequested = false;
  Timer? _timer;
  Timer? _scheduled;
  bool _started = false;
  bool _running = false;
  Map<String, SyncRecord> _decodedEvents = {};
  Future<NostrSyncCodec>? _codec;
  String? _codecPhrase;
  String? _status;

  bool get locked => _storage.syncState?.phrase.isEmpty ?? false;
  String? get phrase => locked ? null : _storage.syncState?.phrase;
  Future<void> unlock() => _run(_storage.unlockSync);
  bool get busy => _running;
  String? get status => _status;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _storage.syncChanges.addListener(_schedule);
    _timer =
        Timer.periodic(const Duration(minutes: 1), (_) => _automaticSync());
    _automaticSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _automaticSync();
  }

  void _schedule() {
    if (phrase == null) {
      _status = null;
      _codec = null;
      _codecPhrase = null;
      _decodedEvents.clear();
      _reads.clear();
      _scheduled?.cancel();
      _scheduled = null;
      notifyListeners();
      return;
    }
    _scheduled ??= Timer(const Duration(seconds: 10), () {
      _scheduled = null;
      _automaticSync();
    });
  }

  void _automaticSync() {
    if (phrase != null && !busy) unawaited(syncNow());
  }

  Future<NostrSyncCodec> _codecFor(String phrase,
      {bool restoring = false}) async {
    if (restoring || _codecPhrase != phrase || _codec == null) {
      _codecPhrase = phrase;
      _decodedEvents.clear();
      _reads.clear();
      _codec = restoring
          ? NostrSyncCodec.fromPhrase(phrase)
          : NostrSyncCodec.fromStoredPhrase(phrase);
    }
    final pending = _codec!;
    try {
      return await pending;
    } catch (_) {
      if (_codec == pending) _codec = null;
      rethrow;
    }
  }

  Future<void> create() async {
    await _run(() async {
      final newPhrase = await generateSyncPhrase();
      await _storage.linkSync(newPhrase, []);
      _status = 'Waiting for first sync';
    });
    if (_started) _automaticSync();
  }

  Future<void> restore(String entered) async {
    await _run(() async {
      final phrase = NostrSyncCodec.normalizePhrase(entered);
      final codec = await _codecFor(phrase, restoring: true);
      final fetched = await _read(codec);
      if (fetched.isEmpty) throw const SyncUnavailable();
      final records = fetched.values.expand((records) => records).toList();
      if (records.isEmpty) {
        throw const FormatException('No sync data found for these words.');
      }
      await _storage.linkSync(phrase, records);
      _status = 'Restored from Nostr';
    });
    if (_started) _automaticSync();
  }

  bool get usesRecoveryCode => phrase?.startsWith('bd2-') ?? false;

  Future<void> switchToWords() async {
    await _run(() async {
      if (!usesRecoveryCode) return;
      await _storage.rotateSyncSecret(await generateSyncPhrase());
      _status = 'Waiting for first sync';
    });
    if (_started) _automaticSync();
  }

  void flushProgress() {
    if (!_started || phrase == null) return;
    if (busy) {
      _flushRequested = true;
    } else {
      _automaticSync();
    }
  }

  Future<void> disconnect() => _run(_storage.unlinkSync);

  Future<void> syncNow() => _run(() async {
        final state = _storage.syncState;
        if (state == null || locked) return;
        try {
          final codec = await _codecFor(state.phrase);
          final started = now().millisecondsSinceEpoch ~/ 1000;
          final fetched = await _read(codec, started: started);
          if (fetched.isEmpty) throw const SyncUnavailable();
          await _storage.mergeSync(state.device, fetched, _relayIds);

          for (final id in fetched.keys) {
            final lastFull = _reads[id]?.full;
            _reads[id] = (
              last: started,
              full: lastFull == null || started - lastFull >= 3600
                  ? started
                  : lastFull
            );
          }
          final current = _storage.syncState;
          if (current == null || current.device != state.device) return;
          final currentSecond = now().millisecondsSinceEpoch ~/ 1000;
          // Make bounded batches and take the oldest first so a growing library
          // does not prevent already queued edits from reaching the relays.
          final pending = current.pending.keys
              .map((key) => current.records[key]!)
              .where((record) =>
                  record.eventSeconds <= currentSecond &&
                  !current.pending[record.key]!.containsAll(fetched.keys))
              .toList()
            ..sort((a, b) => a.changedAt.compareTo(b.changedAt));
          final events = <String, (SyncRecord, NostrEvent)>{};
          for (final record in pending
              .where((r) => current.pending[r.key]!.isEmpty)
              .followedBy(
                  pending.where((r) => current.pending[r.key]!.isNotEmpty))
              .take(32)) {
            final event = await codec.encode(record);
            events[event['id'] as String] = (record, event);
          }

          if (_storage.syncState?.device != state.device) return;
          final accepted = <String, List<SyncRecord>>{};
          await Future.wait(fetched.keys.map((id) async {
            final relay = _relays.firstWhere((relay) => relay.id == id);
            final outgoing = events.values
                .where(
                  (entry) => !current.pending[entry.$1.key]!.contains(id),
                )
                .map((entry) => entry.$2)
                .toList();
            if (outgoing.isEmpty) return;
            try {
              await relay.publish(codec, outgoing, onAccepted: (eventId) {
                (accepted[id] ??= []).add(events[eventId]!.$1);
              });
            } catch (_) {
              // A failed relay leaves its writes queued for a later round.
            }
          }));
          await _storage.acknowledgeSync(state.device, accepted, _relayIds);
          final updated = _storage.syncState;
          if (updated?.device != state.device) return;
          _status = updated!.pending.values.any((relays) => relays.isEmpty)
              ? 'Some changes are waiting to upload'
              : 'Synced';
          if (_started &&
              updated.pending.entries.any((entry) =>
                  entry.value.isEmpty &&
                  (accepted.isNotEmpty ||
                      updated.records[entry.key]!.eventSeconds >
                          currentSecond))) {
            _schedule();
          }
        } on UnsupportedSyncVersion {
          if (_storage.syncState?.device == state.device) {
            _status = 'Update Bassdrive to sync this data';
          }
        } catch (_) {
          if (_storage.syncState?.device == state.device) {
            _status = 'Could not reach sync relays. Changes are saved here.';
          }
        }
      });

  Future<Map<String, List<SyncRecord>>> _read(NostrSyncCodec codec,
      {int? started}) async {
    final fetched = await Future.wait(_relays.map((relay) async {
      final List<NostrEvent> events;
      try {
        // Include the boundary second and late deliveries. Reconcile all
        // history hourly, on restart, and whenever restoring another device.
        final cursor = _reads[relay.id];
        final incremental = cursor != null &&
            started != null &&
            started >= cursor.last &&
            started - cursor.full < 3600;
        events = await relay.read(codec,
            sinceSeconds: incremental ? cursor.last - 120 : null);
      } catch (_) {
        return null;
      }
      return MapEntry(relay.id, events);
    }));
    final decoded = <String, SyncRecord>{};
    final result = <String, List<SyncRecord>>{};
    for (final entry in fetched.nonNulls) {
      final records = result[entry.key] = [];
      for (final event in entry.value) {
        final id = event['id'];
        if (id is! String) continue;
        final record =
            decoded[id] ?? _decodedEvents[id] ?? await codec.decode(event);
        // An invalid copy on one relay must not suppress a valid copy elsewhere.
        if (record != null) {
          decoded[id] = record;
          records.add(record);
        }
      }
    }
    if (result.isNotEmpty) _decodedEvents = decoded;
    return result;
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_running) return;
    _running = true;
    notifyListeners();
    try {
      await task();
    } finally {
      _running = false;
      notifyListeners();
      if (_flushRequested) {
        _flushRequested = false;
        _automaticSync();
      }
    }
  }

  @override
  void dispose() {
    if (_started) {
      _storage.syncChanges.removeListener(_schedule);
      WidgetsBinding.instance.removeObserver(this);
    }
    _timer?.cancel();
    _scheduled?.cancel();
    super.dispose();
  }
}

class SyncUnavailable implements Exception {
  const SyncUnavailable();
}
