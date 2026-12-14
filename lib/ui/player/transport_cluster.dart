import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';
import '../theme/interaction.dart';
import '../theme/component_theme_extensions.dart';
import 'player_layout_scale.dart';
import 'player_view_state.dart';

class TransportCluster extends StatelessWidget {
  const TransportCluster({
    super.key,
    required this.viewState,
    required this.scale,
    required this.onPrimaryPressed,
    this.onSkipBack,
    this.onSkipForward,
  });

  final PlayerViewState viewState;
  final PlayerLayoutScale scale;
  final VoidCallback? onPrimaryPressed;
  final VoidCallback? onSkipBack;
  final VoidCallback? onSkipForward;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controlTheme = theme.extension<TransportControlTheme>() ??
        TransportControlTheme.standard();
    final showSkipButtons = viewState.showTimeline;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSkipButtons)
          _SecondaryControl(
            icon: Icons.replay_10,
            tooltip: 'Back 10 seconds',
            size: controlTheme.secondarySize,
            iconColor: controlTheme.secondaryIcon,
            borderColor: controlTheme.secondaryBackground,
            onPressed: onSkipBack,
          ),
        if (showSkipButtons) SizedBox(width: scale.transportGap),
        _PrimaryControl(
          isLoading: viewState.isLoading,
          isPlaying: viewState.isPlaying,
          size: controlTheme.primarySize,
          iconColor: controlTheme.primaryIcon,
          background: controlTheme.primaryBackground,
          onPressed: viewState.isLoading ? null : onPrimaryPressed,
        ),
        if (showSkipButtons) SizedBox(width: scale.transportGap),
        if (showSkipButtons)
          _SecondaryControl(
            icon: Icons.forward_10,
            tooltip: 'Forward 10 seconds',
            size: controlTheme.secondarySize,
            iconColor: controlTheme.secondaryIcon,
            borderColor: controlTheme.secondaryBackground,
            onPressed: onSkipForward,
          ),
      ],
    );
  }
}

class _PrimaryControl extends StatelessWidget {
  const _PrimaryControl({
    required this.isLoading,
    required this.isPlaying,
    required this.size,
    required this.iconColor,
    required this.background,
    required this.onPressed,
  });

  final bool isLoading;
  final bool isPlaying;
  final double size;
  final Color iconColor;
  final Color background;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: AppInkWell(
          shape: const CircleBorder(),
          onSignal: true,
          onTap: onPressed,
          child: Semantics(
            button: true,
            label: isPlaying ? 'Pause' : 'Play',
            child: Center(
              child: AnimatedSwitcher(
                duration: AppMotion.quick,
                child: isLoading
                    ? SizedBox(
                        key: const ValueKey<String>('loading'),
                        width: size * 0.36,
                        height: size * 0.36,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor: AlwaysStoppedAnimation<Color>(iconColor),
                        ),
                      )
                    : Icon(
                        isPlaying ? Icons.pause : Icons.play_arrow,
                        key: ValueKey<bool>(isPlaying),
                        size: size * 0.52,
                        color: iconColor,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryControl extends StatelessWidget {
  const _SecondaryControl({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.iconColor,
    required this.borderColor,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final Color iconColor;
  final Color borderColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: AppColors.surface,
          shape: CircleBorder(side: BorderSide(color: borderColor, width: 1.5)),
          child: AppInkWell(
            shape: const CircleBorder(),
            onTap: onPressed,
            child: Icon(icon, color: iconColor, size: size * 0.46),
          ),
        ),
      ),
    );
  }
}
