part of 'storage_service.dart';

class StoredSyncState {
  StoredSyncState(this.phrase, this.device, this.records, this.pending);

  factory StoredSyncState.fromJson(Map<String, dynamic> json) {
    final records = [
      for (final record in json['records'] as List)
        SyncRecord.fromJson(record as Map<String, dynamic>),
    ];
    return StoredSyncState(
      json['phrase'] as String,
      json['device'] as String,
      {for (final record in records) record.key: record},
      (json['pending'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(key, (value as List).cast<String>().toSet()),
      ),
    );
  }

  final String phrase;
  final String device;
  final Map<String, SyncRecord> records;

  /// Maps unpublished records to the relays that have already stored them.
  final Map<String, Set<String>> pending;

  Map<String, dynamic> toJson() => {
        'device': device,
        'records': records.values.map((record) => record.toJson()).toList(),
        'pending': pending.map((key, relays) => MapEntry(key, relays.toList())),
      };
}

extension StorageSync on StorageService {
  ValueListenable<int> get syncChanges => _syncChanges;

  StoredSyncState? get syncState => _storedSyncState;

  static const _vault = FlutterSecureStorage(
    iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device),
  );
  String _secretKey(String device) => 'bassdrive.sync.$device';

  Future<void> _deleteSyncSecret() async {
    final device = syncState?.device;
    if (device != null) await _vault.delete(key: _secretKey(device));
  }

  Future<StoredSyncState?> _readSyncState() async {
    final stored = _prefs!.getString(StorageService._syncKey);
    if (stored == null) return null;
    try {
      final json = jsonDecode(stored) as Map<String, dynamic>;
      final device = json['device'] as String;
      final legacy = json.containsKey('phrase');
      if (!legacy) {
        // Even when the keyring is locked, keep recording offline edits.
        try {
          json['phrase'] = await _vault.read(key: _secretKey(device)) ?? '';
        } catch (_) {
          json['phrase'] = '';
        }
      }
      final state = StoredSyncState.fromJson(json);
      if (legacy) {
        await _vault.write(key: _secretKey(device), value: state.phrase);
        await _saveSyncState(state);
      }
      for (final key in _prefs!
          .getKeys()
          .where((k) => k.startsWith('${StorageService._progressKey}.'))) {
        try {
          final value =
              jsonDecode(_prefs!.getString(key)!) as Map<String, dynamic>;
          if (value.remove('syncDevice') != device) continue;
          final at = value.remove('syncAt') as int;
          final progress = ListeningProgress.fromJson(value);
          final record = SyncRecord(
              SyncField.progress, progress.episodeId, value, at, device);
          final old = state.records[record.key];
          if (old == null || record.isNewerThan(old)) {
            state.records[record.key] = record;
            state.pending[record.key] = {};
          }
        } catch (_) {
          // A malformed checkpoint must not hide other pending edits.
        }
      }
      _dropResetProgress(state);
      return state;
    } catch (_) {
      // Keep the original snapshot if the secure store is locked.
      return null;
    }
  }

  Future<void> unlockSync() => _queueAppStateWrite(() async {
        final current = syncState;
        if (current == null || current.phrase.isNotEmpty) return;
        final secret = await _vault.read(key: _secretKey(current.device));
        if (secret == null || secret.isEmpty) {
          throw StateError('Recovery code unavailable');
        }
        _storedSyncState = StoredSyncState(
            secret, current.device, current.records, current.pending);
        _syncChanges.value++;
      });

  Future<void> _installLink(StoredSyncState state) async {
    final key = _secretKey(state.device);
    await _vault.write(key: key, value: state.phrase);
    try {
      await _saveSyncState(state, notify: true);
    } catch (_) {
      await _vault.delete(key: key);
      rethrow;
    }
  }

  Future<void> rotateSyncSecret(String phrase) => _queueAppStateWrite(() async {
        final old = syncState!;
        final records = Map.of(old.records);
        final next = StoredSyncState(phrase, newSyncDeviceId(), records,
            {for (final key in records.keys) key: <String>{}});
        await _installLink(next);
        await _vault.delete(key: _secretKey(old.device));
      });

  Future<void> _saveSyncState(StoredSyncState state,
      {bool notify = false}) async {
    if (!await _prefs!.setString(
      StorageService._syncKey,
      jsonEncode(state.toJson()),
    )) {
      throw StateError('Could not save sync state');
    }
    _storedSyncState = state;
    if (notify) _syncChanges.value++;
  }

  Future<void> linkSync(String phrase, List<SyncRecord> remote) =>
      _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();
        if (_prefs!.containsKey(StorageService._syncKey)) {
          throw StateError('Sync is already linked or locked');
        }
        final state = StoredSyncState(phrase, newSyncDeviceId(), {}, {});
        final imported = _mergeRecords(state, remote);
        void seed(SyncField field, String id, Object value) {
          if (!state.records.containsKey('${field.name}:$id')) {
            _setLocalSyncRecord(state, field, id, value);
          }
        }

        for (final id in _ensureFavouritesCache()) {
          seed(SyncField.favourite, id, true);
        }
        for (final id in _followedShowsCache) {
          seed(SyncField.followedShow, id, true);
        }
        final reset = state.records['progressReset:'];
        if (reset == null) {
          for (final id in _ensureCompletedCache()) {
            seed(SyncField.completed, id, true);
          }
        }
        for (final progress in (await getAllProgress()).values) {
          final remote = state.records['progress:${progress.episodeId}'];
          final playedAt = progress.lastPlayed.millisecondsSinceEpoch;
          if (playedAt > (reset?.changedAt ?? -1) &&
              playedAt > (remote?.changedAt ?? -1)) {
            _setLocalSyncRecord(
              state,
              SyncField.progress,
              progress.episodeId,
              progress.toJson(),
            );
          }
        }
        seed(SyncField.profile, '', true);

        await _applySyncRecords(state, [
          for (final record in imported)
            if (identical(state.records[record.key], record)) record,
        ]);
        await _installLink(state);
      });

  Future<void> unlinkSync() => _queueAppStateWrite(() async {
        if (_prefs == null) await initialize();
        await _deleteSyncSecret();
        if (!await _prefs!.remove(StorageService._syncKey)) {
          throw StateError('Could not disconnect sync');
        }
        _storedSyncState = null;
        _syncChanges.value++;
      });

  Future<void> _rememberSyncChange(
    SyncField field,
    String id,
    Object? value,
  ) =>
      _rememberSyncChanges(id, {field: value});

  Future<void> _rememberSyncChanges(
    String id,
    Map<SyncField, Object?> changes,
  ) async {
    final current = syncState;
    if (current == null) return;
    final state = StoredSyncState(
      current.phrase,
      current.device,
      Map.of(current.records),
      Map.of(current.pending),
    );
    for (final change in changes.entries) {
      _setLocalSyncRecord(state, change.key, id, change.value);
    }
    await _saveSyncState(state, notify: true);
  }

  void _setLocalSyncRecord(
    StoredSyncState state,
    SyncField field,
    String id,
    Object? value,
  ) {
    final record = _localRecord(state, field, id, value);
    state.records[record.key] = record;
    state.pending[record.key] = {};
    if (field == SyncField.progressReset) _dropResetProgress(state);
  }

  SyncRecord _localRecord(
      StoredSyncState state, SyncField field, String id, Object? value) {
    final key = '${field.name}:$id';
    final previous = state.records[key];
    var time = DateTime.now().millisecondsSinceEpoch;
    final reset = state.records['progressReset:'];
    if (_isListeningField(field) && reset != null) {
      final afterReset = (reset.eventSeconds + 1) * 1000;
      if (time < afterReset) time = afterReset;
    }
    if (field == SyncField.progressReset) {
      for (final record in state.records.values) {
        if (_isListeningField(record.field) && record.changedAt >= time) {
          time = record.changedAt + 1;
        }
      }
    }
    if (previous != null) {
      // A relay replaces an addressable event at whole-second precision.
      final minimum = previous.device == state.device
          ? (previous.eventSeconds + 1) * 1000
          : previous.changedAt + 1;
      if (minimum > time) time = minimum;
    }
    return SyncRecord(field, id, value, time, state.device);
  }

  bool _isListeningField(SyncField field) =>
      field == SyncField.progress || field == SyncField.completed;

  void _dropResetProgress(StoredSyncState state) {
    final reset = state.records['progressReset:'];
    if (reset == null) return;
    state.records.removeWhere((key, record) {
      final cleared =
          _isListeningField(record.field) && !record.isNewerThan(reset);
      if (cleared) state.pending.remove(key);
      return cleared;
    });
  }

  List<SyncRecord> _mergeRecords(
      StoredSyncState state, List<SyncRecord> incoming) {
    final changed = <String>{};
    for (final record in incoming) {
      final local = state.records[record.key];
      if (local != null && !record.isNewerThan(local)) continue;
      state.records[record.key] = record;
      state.pending.remove(record.key);
      changed.add(record.key);
    }
    _dropResetProgress(state);
    return [
      for (final key in changed)
        if (state.records[key] case final record?) record,
    ];
  }

  Future<void> mergeSync(
    String device,
    Map<String, List<SyncRecord>> fetched,
    Set<String> relayIds,
  ) =>
      _queueAppStateWrite(() async {
        final current = syncState;
        if (current == null || current.device != device) return;
        final state = StoredSyncState(
          current.phrase,
          current.device,
          Map.of(current.records),
          Map.of(current.pending),
        );
        final imported = _mergeRecords(
            state, fetched.values.expand((records) => records).toList());
        final acknowledged = _acknowledgeSync(state, fetched, relayIds);
        if (imported.isEmpty && !acknowledged) return;
        await _applySyncRecords(state, imported);
        await _saveSyncState(state);
      });

  Future<void> acknowledgeSync(
    String device,
    Map<String, List<SyncRecord>> accepted,
    Set<String> relayIds,
  ) =>
      _queueAppStateWrite(() async {
        final current = syncState;
        if (current == null || current.device != device) return;
        final state = StoredSyncState(
          current.phrase,
          current.device,
          current.records,
          Map.of(current.pending),
        );
        if (_acknowledgeSync(state, accepted, relayIds)) {
          await _saveSyncState(state);
        }
      });

  bool _acknowledgeSync(
    StoredSyncState state,
    Map<String, List<SyncRecord>> accepted,
    Set<String> relayIds,
  ) {
    var changed = false;
    for (final MapEntry(key: relay, value: records) in accepted.entries) {
      for (final record in records) {
        final current = state.records[record.key];
        final acknowledgements = state.pending[record.key];
        if (acknowledgements == null ||
            acknowledgements.contains(relay) ||
            current?.device != record.device ||
            current?.changedAt != record.changedAt) {
          continue;
        }
        changed = true;
        final next = {...acknowledgements, relay};
        if (next.containsAll(relayIds)) {
          state.pending.remove(record.key);
        } else {
          state.pending[record.key] = next;
        }
      }
    }
    return changed;
  }

  Future<void> _applySyncRecords(
      StoredSyncState state, List<SyncRecord> changed) async {
    if (changed.isEmpty) return;
    final favourites = Set.of(_ensureFavouritesCache());
    final followed = Set.of(_followedShowsCache);
    final completed = Set.of(_ensureCompletedCache());
    final reset =
        changed.any((record) => record.field == SyncField.progressReset);
    if (reset) {
      for (final key in _prefs!.getKeys()) {
        if (key.startsWith('${StorageService._progressKey}.')) {
          await _prefs!.remove(key);
        }
      }
      completed.clear();
      await clearLastPlayedEpisode();
      // Replay newer progress across the reset, including pending local writes.
      changed = state.records.values.toList();
    }

    var progressChanged = reset;
    for (final record in changed) {
      switch (record.field) {
        case SyncField.favourite:
          _applyMembership(favourites, record);
        case SyncField.followedShow:
          _applyMembership(followed, record);
        case SyncField.completed:
          _applyMembership(completed, record);
          progressChanged = true;
        case SyncField.progress:
          final key = '${StorageService._progressKey}.${record.id}';
          final value = record.value;
          if (value == null) {
            await _prefs!.remove(key);
          } else {
            await _prefs!.setString(key, jsonEncode(value));
          }
          progressChanged = true;
        case SyncField.progressReset:
        case SyncField.profile:
          break;
      }
    }
    if (!setEquals(favourites, _favouritesCache)) {
      await _prefs!
          .setStringList(StorageService._favouritesKey, favourites.toList());
      _favouritesCache = favourites;
      _favouritesVersion.value++;
    }
    if (!setEquals(followed, _followedShowsCache)) {
      await _prefs!
          .setStringList(StorageService._followedShowsKey, followed.toList());
      _followedShowsCache = followed;
      _followedShowsVersion.value++;
    }
    if (!setEquals(completed, _completedCache)) {
      await _prefs!
          .setStringList(StorageService._completedKey, completed.toList());
      _completedCache = completed;
    }
    if (progressChanged) _progressVersion.value++;
  }

  void _applyMembership(Set<String> ids, SyncRecord record) {
    if (record.value == true) {
      ids.add(record.id);
    } else {
      ids.remove(record.id);
    }
  }
}
