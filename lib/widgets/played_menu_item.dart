import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import 'interactive_tile.dart';

/// Capture the requested state when the menu opens, even if sync arrives
/// before the user selects the action.
PopupMenuItem<T> playedMenuItem<T>(
    BuildContext context, StorageService storage, Episode episode) {
  final played = storage.isInitialized &&
      storage.getProgressSync(episode.id)?.isCompleted == true;
  return AppMenuItem<T>(
    onTap: () async {
      try {
        if (played) {
          await storage.markEpisodeUnplayed(episode.id);
        } else {
          await storage.markEpisodeCompleted(episode.id);
        }
      } catch (_) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not update played status. Try again.')),
        );
      }
    },
    child: Row(children: [
      Icon(played ? Icons.radio_button_unchecked : Icons.check_circle_outline,
          size: 20),
      const SizedBox(width: AppSpacing.sm),
      Flexible(child: Text(played ? 'Mark as unplayed' : 'Mark as played')),
    ]),
  );
}
