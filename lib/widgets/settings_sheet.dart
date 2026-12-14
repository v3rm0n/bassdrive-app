import 'package:flutter/material.dart';

import '../screens/listening_stats_screen.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../services/sync/app_sync_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import 'action_strip.dart';
import 'sync_settings_dialog.dart';
import 'interactive_tile.dart';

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
                builder: (context, enabled, _) => InteractionLayer(
                    inset:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: SwitchListTile(
                      hoverColor: Colors.transparent,
                      title: const Text('Auto-cache played episodes'),
                      value: enabled,
                      onChanged: storageService.setAutoDownloadEnabled,
                      activeThumbColor: AppColors.onSignal,
                      activeTrackColor: AppColors.signal,
                    )),
              ),
            ValueListenableBuilder<EndOfEpisodeBehavior>(
              valueListenable: storageService.endOfEpisodeBehaviorListenable,
              builder: (context, behavior, _) => _EpisodeEndMenu(
                behavior: behavior,
                onSelected: storageService.setEndOfEpisodeBehavior,
              ),
            ),
            InteractiveTile(
              leading: const Icon(Icons.bar_chart),
              title: const Text('Listening stats'),
              onTap: () => Navigator.pop(context, true),
            ),
            InteractiveTile(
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
            InteractiveTile(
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
            InteractiveTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Clear all app state'),
              iconColor: AppColors.error,
              textColor: AppColors.error,
              onTap: () => _confirmReset(
                context,
                title: 'Clear all app state?',
                message: 'Clear saved settings, favourites, followed shows, '
                    'and listening history on this device? '
                    'Downloaded audio and the download list stay on this device.'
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
      actions: const [ConfirmActions(label: 'Clear')],
    ),
  );

  if (confirmed == true) {
    await action();
  }
}

class _EpisodeEndMenu extends StatelessWidget {
  const _EpisodeEndMenu({required this.behavior, required this.onSelected});

  final EndOfEpisodeBehavior behavior;
  final ValueChanged<EndOfEpisodeBehavior> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: LayoutBuilder(builder: (context, bounds) {
        final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
        final stacked = bounds.maxWidth < 320 * scale;
        final width = stacked ? bounds.maxWidth : 156.0 * scale;
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text('When episode ends',
                style: Theme.of(context).textTheme.titleMedium),
            _menu(context, width, stacked ? width : width + 20),
          ],
        );
      }),
    );
  }

  Widget _menu(BuildContext context, double width, double menuWidth) {
    final theme = Theme.of(context);
    return MenuAnchor(
      alignmentOffset: Offset(width - menuWidth, 4),
      menuChildren: [
        for (final option in EndOfEpisodeBehavior.values)
          MenuItemButton(
            requestFocusOnHover: false,
            onPressed: () => onSelected(option),
            style: InteractionLayer.buttonStyle(InteractionLayer.row).copyWith(
              minimumSize: WidgetStatePropertyAll(Size(menuWidth - 10, 42)),
              foregroundColor: WidgetStatePropertyAll(option == behavior
                  ? AppColors.signal
                  : AppColors.textPrimary),
              textStyle: WidgetStatePropertyAll(theme.textTheme.titleMedium),
            ),
            trailingIcon: option == behavior
                ? const Icon(Icons.check_rounded,
                    color: AppColors.signal, size: 20)
                : null,
            child: Semantics(
                selected: option == behavior, child: Text(option.label)),
          ),
      ],
      builder: (context, controller, _) => Semantics(
        expanded: controller.isOpen,
        child: SizedBox(
            width: width,
            child: OutlinedButton(
              key: const ValueKey('episode-end-menu'),
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              style:
                  InteractionLayer.buttonStyle(InteractionLayer.row).copyWith(
                padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 10)),
                minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
              ),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: Text(behavior.label)),
                    const SizedBox(width: 12),
                    Icon(
                        controller.isOpen
                            ? Icons.expand_less
                            : Icons.expand_more,
                        size: 20,
                        color: AppColors.textSecondary),
                  ]),
            )),
      ),
    );
  }
}
