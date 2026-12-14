import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/show.dart';
import '../services/audio_player_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import 'listenable_selector.dart';

/// Plays an episode in place without navigating away from the list.
class EpisodePlayButton extends StatelessWidget {
  const EpisodePlayButton({
    super.key,
    required this.player,
    required this.episode,
    required this.show,
    this.latest = false,
    this.filled = false,
  });

  final AudioPlayerService player;
  final Episode episode;
  final Show? show;
  final bool latest;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return ListenableSelector(
      listenable: player,
      select: () {
        final current = player.currentEpisode?.id == episode.id;
        return (
          current: current,
          busy: current && player.isLoading,
          playing: current && player.isPlaying && !player.hasError,
        );
      },
      builder: (context, state) {
        final (:current, :busy, :playing) = state;
        final label = latest
            ? 'latest from ${show?.name ?? episode.show}'
            : '${episode.title} ${episode.dateLabel ?? ''}'.trim();
        return IconButton(
          tooltip:
              busy ? 'Loading $label' : '${playing ? 'Pause' : 'Play'} $label',
          onPressed: busy
              ? null
              : () async {
                  if (current &&
                      !player.hasError &&
                      !player.isEpisodeRestored) {
                    await player.togglePlayPause();
                  } else {
                    await player.playEpisode(episode,
                        showEpisodes: show?.episodes);
                  }
                  if (!context.mounted ||
                      player.currentEpisode?.id != episode.id ||
                      !player.hasError) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content:
                          Text('Could not play this episode. Try again.')));
                },
          style: filled
              ? InteractionLayer.buttonStyle(const CircleBorder(),
                      onSignal: true)
                  .merge(IconButton.styleFrom(
                      backgroundColor: AppColors.signal,
                      foregroundColor: AppColors.onSignal,
                      minimumSize: const Size.square(36),
                      padding: const EdgeInsets.all(5)))
              : null,
          icon: busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: filled ? AppColors.onSignal : AppColors.signal,
                  size: 28),
        );
      },
    );
  }
}
