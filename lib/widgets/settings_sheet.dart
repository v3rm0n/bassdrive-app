import 'package:flutter/material.dart';

import '../screens/listening_stats_screen.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../services/sync/app_sync_service.dart';
import 'sync_settings_dialog.dart';
import '../ui/theme/app_theme_tokens.dart';

extension EndOfEpisodeBehaviorLabel on EndOfEpisodeBehavior {
  String get label => switch (this) {
        EndOfEpisodeBehavior.stop => 'Stop',
        EndOfEpisodeBehavior.nextInShow => 'Next in show',
        EndOfEpisodeBehavior.handoffToLive => 'Switch to live',
      };
}

Future<void> showSettingsSheet(
  BuildContext context, {
  required StorageService storageService,
}) async {
  final openStats = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text('Settings', style: AppTypography.display(size: 28)),
            ),
            if (DownloadService.isSupported)
              ValueListenableBuilder<bool>(
                valueListenable: storageService.autoDownloadListenable,
                builder: (context, enabled, _) => SwitchListTile(
                  title: const Text('Auto-cache played episodes'),
                  value: enabled,
                  onChanged: storageService.setAutoDownloadEnabled,
                  activeThumbColor: AppColors.onSignal,
                  activeTrackColor: AppColors.signal,
                ),
              ),
            ValueListenableBuilder<EndOfEpisodeBehavior>(
              valueListenable: storageService.endOfEpisodeBehaviorListenable,
              builder: (context, behavior, _) => ListTile(
                title: const Text('When episode ends'),
                trailing: DropdownButton<EndOfEpisodeBehavior>(
                  value: behavior,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final option in EndOfEpisodeBehavior.values)
                      DropdownMenuItem(
                          value: option, child: Text(option.label)),
                  ],
                  onChanged: (option) async {
                    if (option != null) {
                      await storageService.setEndOfEpisodeBehavior(option);
                    }
                  },
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart),
              title: const Text('Listening stats'),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sync across devices'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => SyncSettingsDialog(
                  service: AppSyncService.instance,
                ),
              ),
            ),
            const Divider(color: AppColors.outline),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Clear listening progress'),
              onTap: () => _confirmReset(
                context,
                title: 'Clear listening progress?',
                message: storageService.syncState == null
                    ? 'Remove all saved playback positions and completion history?'
                    : 'Remove playback positions and completion history on all linked devices?',
                action: storageService.clearAllProgress,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Clear all app state'),
              iconColor: AppColors.error,
              textColor: AppColors.error,
              onTap: () => _confirmReset(
                context,
                title: 'Clear all app state?',
                message:
                    'Clear saved settings, favourites, followed shows, listening '
                    'history, and the download list on this device? '
                    'Downloaded audio files stay on this device.'
                    '${storageService.syncState == null ? '' : ' This also disconnects sync.'}',
                action: storageService.clearAllAppState,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  if (openStats == true && context.mounted) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) =>
            ListeningStatsScreen(storageService: storageService),
      ),
    );
  }
}

Future<void> _confirmReset(
  BuildContext context, {
  required String title,
  required String message,
  required Future<void> Function() action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.onSignal,
          ),
          child: const Text('Clear'),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    await action();
  }
}
