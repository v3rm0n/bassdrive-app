import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../services/storage_service.dart';
import '../ui/player/shortwave_wordmark.dart';
import '../ui/theme/app_theme_tokens.dart';
import 'listenable_selector.dart';

/// Keep the artwork and the row at their original size when the status changes.
class PlayedOverlay extends StatelessWidget {
  const PlayedOverlay({super.key, required this.child, this.badge});

  final Widget child;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Stack(children: [
        child,
        if (badge != null) Positioned.fill(child: badge!),
      ]);
}

enum PlayedStyle { inline, compact, cover, poster }

/// Show rows represent the latest recording, not the entire catalogue.
class EpisodePlayedBadge extends StatelessWidget {
  const EpisodePlayedBadge({
    super.key,
    required this.episode,
    required this.storage,
    this.latest = false,
    this.style = PlayedStyle.inline,
  });

  final Episode episode;
  final StorageService storage;
  final bool latest;
  final PlayedStyle style;

  @override
  Widget build(BuildContext context) => ListenableSelector<bool>(
        listenable: storage.progressListenable,
        select: () =>
            storage.isInitialized &&
            storage.getProgressSync(episode.id)?.isCompleted == true,
        builder: (_, played) => played
            ? PlayedBadge(latest: latest, style: style)
            : const SizedBox.shrink(),
      );
}

class PlayedBadge extends StatelessWidget {
  const PlayedBadge(
      {super.key, this.latest = false, this.style = PlayedStyle.inline});

  final bool latest;
  final PlayedStyle style;

  @override
  Widget build(BuildContext context) {
    final label = latest ? 'Latest played' : 'Played';
    const icon = Icon(Icons.check_circle_rounded,
        size: 15, color: AppColors.textSecondary);
    switch (style) {
      case PlayedStyle.cover:
        return DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(AppRadii.sm)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x000E0B15), Color(0xFF0E0B15)],
              stops: [.5, 1],
            ),
          ),
          child: FractionallySizedBox(
            widthFactor: .82,
            heightFactor: .20,
            alignment: const Alignment(0, .775),
            child: Tooltip(message: label, child: const PlayedWordmark()),
          ),
        );
      case PlayedStyle.poster:
        return Tooltip(
          message: label,
          child: const SizedBox(width: 74, height: 18, child: PlayedWordmark()),
        );
      case PlayedStyle.compact:
        return Tooltip(
            message: label,
            child:
                const Padding(padding: EdgeInsets.only(left: 4), child: icon));
      case PlayedStyle.inline:
        return Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            icon,
            const SizedBox(width: 4),
            Flexible(
                child: Text(label,
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(color: AppColors.textSecondary))),
          ]),
        );
    }
  }
}
