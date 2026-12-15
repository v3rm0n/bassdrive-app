import 'package:flutter/material.dart';

import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';
import '../ui/player/player_hero_cover.dart';
import '../ui/player/volume_control.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import '../utils/platform_utils.dart';
import 'played_badge.dart';

/// Compact broadcast transport dock shown above bottom navigation (mobile)
/// or at the bottom of the content console (desktop) while browsing lists.
class MiniPlayer extends StatelessWidget {
  final AudioPlayerService playerService;
  final StorageService storageService;
  final String? nowPlaying;
  final ShowIndex? showIndex;
  final VoidCallback onTap;

  const MiniPlayer({
    super.key,
    required this.playerService,
    required this.storageService,
    this.nowPlaying,
    this.showIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: playerService,
      builder: (context, _) {
        final episode = playerService.currentEpisode;
        final isLive = playerService.isLive;
        if (!isLive && episode == null) {
          return const SizedBox.shrink();
        }

        final theme = Theme.of(context);
        final isPlaying = playerService.isPlaying;
        final isLoading = playerService.isLoading;
        final accent = isLive ? AppColors.onAir : AppColors.signal;

        final double progress =
            (!isLive && playerService.duration.inMilliseconds > 0)
                ? (playerService.position.inMilliseconds /
                        playerService.duration.inMilliseconds)
                    .clamp(0.0, 1.0)
                : 0.0;

        final kickerText =
            switch ((playerService.isReconnecting, isLive, isPlaying)) {
          (true, _, _) => 'RECONNECTING',
          (_, true, true) => 'LIVE',
          (_, true, false) => 'LIVE · PAUSED',
          (_, false, true) => 'ARCHIVE',
          _ => 'ARCHIVE · PAUSED',
        };
        final liveTitle = playerService.liveNowPlaying ?? nowPlaying;
        final String headline = isLive
            ? (liveTitle != null
                ? 'Bassdrive Live · $liveTitle'
                : 'Bassdrive Live')
            : '${episode!.title} · ${episode.dateLabel ?? episode.show}';

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Material(
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            color: AppColors.surface,
            child: AppInkWell(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              onTap: onTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isLive && progress > 0)
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 2,
                      color: AppColors.signal,
                      backgroundColor: AppColors.outline,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        PlayedOverlay(
                            badge: isLive || episode == null
                                ? null
                                : EpisodePlayedBadge(
                                    episode: episode,
                                    storage: storageService,
                                    style: PlayedStyle.cover),
                            child: PlayerHeroCover(
                                name: isLive
                                    ? liveTitle ?? 'Bassdrive'
                                    : episode!.show,
                                episode: isLive ? null : episode,
                                show: showIndex?.shows[episode?.show],
                                size: 46)),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: isPlaying
                                          ? accent
                                          : AppColors.textMuted,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                      child: Text(
                                    kickerText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.kicker(
                                      size: 10,
                                      color: isPlaying
                                          ? accent
                                          : AppColors.textMuted,
                                    ),
                                  )),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                headline,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        if (isLoading)
                          const Padding(
                            padding: EdgeInsets.all(10),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else
                          IconButton(
                            onPressed: playerService.togglePlayPause,
                            tooltip: isPlaying ? 'Pause' : 'Play',
                            icon: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: AppColors.textPrimary,
                              size: 26,
                            ),
                          ),
                        if (PlatformUtils.supportsVolumeControl &&
                            MediaQuery.sizeOf(context).width >= 720)
                          SizedBox(
                            width: 148,
                            child: VolumeControl(playerService: playerService),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
