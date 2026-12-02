import 'package:flutter/material.dart';

import '../../services/audio_player_service.dart';
import '../theme/app_theme_tokens.dart';

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, required this.playerService});

  final AudioPlayerService playerService;

  @override
  Widget build(BuildContext context) {
    final volume = playerService.effectiveVolume;
    final icon = switch (volume) {
      0 => Icons.volume_off_rounded,
      < 0.5 => Icons.volume_down_rounded,
      _ => Icons.volume_up_rounded,
    };

    return Row(
      children: [
        IconButton(
          icon: Icon(icon, size: 20),
          color: AppColors.textSecondary,
          tooltip: playerService.isMuted ? 'Unmute' : 'Mute',
          onPressed: playerService.toggleMute,
        ),
        Expanded(
          child: Semantics(
            label: 'Volume',
            child: Slider(
              value: volume,
              onChanged: playerService.setVolume,
            ),
          ),
        ),
      ],
    );
  }
}
