import 'package:flutter/material.dart';

import '../../models/broadcast_schedule.dart';
import '../../models/scheduled_show.dart';
import '../../services/audio_player_service.dart';

@immutable
class PlayerViewState {
  const PlayerViewState({
    required this.isPlaying,
    required this.isLoading,
    required this.isLive,
    required this.hasContent,
    required this.title,
    required this.subtitle,
    required this.position,
    required this.duration,
    this.detail,
    this.coverName = 'Bassdrive',
    this.slot,
  });

  final bool isPlaying;
  final bool isLoading;
  final bool isLive;
  final bool hasContent;
  final String title;
  final String subtitle;

  final String coverName;
  final ScheduledShow? slot;

  final String? detail;
  final Duration position;
  final Duration duration;

  bool get showTimeline => !isLive && hasContent;

  bool get canSeek => duration > Duration.zero;

  factory PlayerViewState.fromService(
    AudioPlayerService service, {
    String? nowPlaying,
    ScheduledShow? slot,
  }) {
    final episode = service.isLive ? null : service.currentEpisode;
    final metadata = (service.liveNowPlaying ?? nowPlaying)?.trim();
    final liveTitle =
        metadata == null || metadata.isEmpty ? slot?.name : metadata;
    final show = episode?.show ?? liveTitle ?? 'Bassdrive';
    final parts = show.split(RegExp(r'\s+(?:-|with)\s+', caseSensitive: false));
    final title = episode?.title ?? liveTitle ?? 'Bassdrive live';
    final scheduled = episode == null &&
        slot != null &&
        (liveTitle == slot.name || matchesShowName(slot.name, show));

    // ICY text can contain artist – track. Only split a host when a show
    // name or an explicit byline supports the attribution.
    final splitHost = parts.length == 2 &&
        parts.every((part) => part.isNotEmpty) &&
        (episode == null
            ? (show.contains(' with ') ||
                (scheduled && matchesShowName(slot.name, parts.first)))
            : (title == '${parts.first} with ${parts.last}' || title == show));
    final String subtitle;
    if (splitHost) {
      subtitle = 'with ${parts.last}';
    } else if (episode != null) {
      subtitle = episode.show;
    } else if (!service.isLive) {
      subtitle = 'Press play to tune in to the live stream';
    } else {
      subtitle = liveTitle == null
          ? 'Worldwide drum & bass, around the clock'
          : 'Bassdrive live';
    }

    return PlayerViewState(
      isPlaying: service.isPlaying,
      isLoading: service.isLoading,
      isLive: service.isLive,
      hasContent: service.isLive || episode != null,
      title: splitHost ? parts.first : title,
      subtitle: subtitle,
      coverName: show,
      slot: scheduled ? slot : null,
      detail: episode?.dateLabel,
      position: service.position,
      duration: service.duration,
    );
  }
}
