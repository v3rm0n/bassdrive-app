import 'package:flutter/material.dart';

import '../../services/audio_player_service.dart';
import '../theme/app_theme_tokens.dart';

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, required this.playerService});

  final AudioPlayerService playerService;

  @override
  Widget build(BuildContext context) {
    final volume = playerService.effectiveVolume;
    final muted = volume == 0;
    final icon = switch (volume) {
      0 => Icons.volume_off_rounded,
      < 0.5 => Icons.volume_down_rounded,
      _ => Icons.volume_up_rounded,
    };

    return Row(
      children: [
        IconButton(
          icon: Icon(icon, size: 18),
          color: muted ? AppColors.textMuted : AppColors.textSecondary,
          tooltip: playerService.isMuted ? 'Unmute' : 'Mute',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: playerService.toggleMute,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              padding: EdgeInsets.zero,
              activeTrackColor: AppColors.textSecondary,
              inactiveTrackColor: AppColors.outline,
              thumbColor: AppColors.textPrimary,
              overlayColor: AppColors.textPrimary.withValues(alpha: 0.14),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Semantics(
              label: 'Volume',
              child: Slider(
                value: volume,
                onChanged: playerService.setVolume,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
