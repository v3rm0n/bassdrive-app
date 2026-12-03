import '../../models/listening_progress.dart';

enum SyncField {
  favourite,
  followedShow,
  progress,
  completed,
  progressReset,
  profile
}

/// A null value records a removal. Keep it so an offline device cannot
/// resurrect an older value when it reconnects.
class SyncRecord {
  const SyncRecord(
      this.field, this.id, this.value, this.changedAt, this.device);

  factory SyncRecord.fromJson(Map<String, dynamic> json) {
    final field = SyncField.values.byName(json['field'] as String);
    final id = json['id'] as String;
    final value = json['value'];
    final changedAt = json['at'] as int;
    final device = json['device'] as String;
    if (changedAt < 0 ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(device) ||
        ((field == SyncField.progressReset || field == SyncField.profile)
            ? id.isNotEmpty
            : id.isEmpty)) {
      throw const FormatException('Invalid sync record');
    }
    if (value != null) {
      if (field == SyncField.progress) {
        final progress =
            ListeningProgress.fromJson(value as Map<String, dynamic>);
        if (progress.episodeId != id) {
          throw const FormatException('Mismatched episode ID');
        }
      } else if (value != true) {
        throw const FormatException('Invalid sync value');
      }
    }
    return SyncRecord(field, id, value, changedAt, device);
  }

  final SyncField field;
  final String id;
  final Object? value;
  final int changedAt;
  final String device;

  String get key => '${field.name}:$id';
  int get eventSeconds => changedAt ~/ 1000;

  bool isNewerThan(SyncRecord other) =>
      changedAt > other.changedAt ||
      (changedAt == other.changedAt && device.compareTo(other.device) > 0);

  Map<String, dynamic> toJson() => {
        'field': field.name,
        'id': id,
        'value': value,
        'at': changedAt,
        'device': device,
      };
}
