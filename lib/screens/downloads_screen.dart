import 'package:flutter/material.dart';
import '../models/episode.dart';
import '../services/audio_player_service.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../widgets/episode_list_item.dart';

class DownloadsScreen extends StatefulWidget {
  final AudioPlayerService playerService;
  final StorageService storageService;
  final VoidCallback? onPlayEpisode;
  const DownloadsScreen({
    super.key,
    required this.playerService,
    required this.storageService,
    this.onPlayEpisode,
  });

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  final DownloadService _downloadService = DownloadService();
  final Set<String> _deletingDownloads = {};

  @override
  void initState() {
    super.initState();
    _downloadService.addListener(_onDownloadStateChanged);
  }

  @override
  void dispose() {
    _downloadService.removeListener(_onDownloadStateChanged);
    super.dispose();
  }

  void _onDownloadStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _deleteAllDownloads() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete All Downloads'),
        content: const Text(
          'Are you sure you want to delete all downloaded episodes? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final remaining = await _downloadService.deleteAllDownloads();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(remaining == 0
                ? 'All downloads deleted'
                : 'Could not delete $remaining '
                    '${remaining == 1 ? 'download' : 'downloads'}. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _deleteDownload(String episodeId, String episodeName) async {
    // Remove the dismissed row while its file and metadata are being deleted.
    if (!_deletingDownloads.add(episodeId)) return;
    setState(() {});
    var message = 'Could not delete "$episodeName"';
    try {
      await _downloadService.deleteDownload(episodeId);
      if (!_downloadService.downloadedEpisodes.containsKey(episodeId)) {
        message = 'Deleted "$episodeName"';
      }
    } catch (error) {
      debugPrint('Error deleting download: $error');
    }

    if (_downloadService.downloadedEpisodes.containsKey(episodeId) && mounted) {
      // Let Dismissible leave the tree before restoring a failed deletion.
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    setState(() => _deletingDownloads.remove(episodeId));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  String _formatStorageSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downloadedEpisodes = _downloadService.downloadedEpisodes.values
        .where((episode) => !_deletingDownloads.contains(episode.episodeId))
        .toList()
      ..sort((a, b) => b.downloadedAt.compareTo(a.downloadedAt));
    final totalBytes = _downloadService.totalDownloadedBytes;
    final usageRatio =
        (totalBytes / DownloadService.maxStorageBytes).clamp(0.0, 1.0);
    final storageLimit = _formatStorageSize(DownloadService.maxStorageBytes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Downloads'),
        actions: [
          if (downloadedEpisodes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: TextButton.icon(
                onPressed: _deleteAllDownloads,
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Delete All'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Storage usage summary
          Container(
            margin: const EdgeInsets.all(AppSpacing.md),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: AppColors.outlineStrong),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceRaised,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: const Icon(
                        Icons.storage_rounded,
                        size: 20,
                        color: AppColors.signal,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'STORAGE',
                            style: AppTypography.kicker(
                              size: 10,
                              color: AppColors.signal,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${downloadedEpisodes.length} ${downloadedEpisodes.length == 1 ? 'episode' : 'episodes'} · ${_formatStorageSize(totalBytes)} of $storageLimit',
                            style: theme.textTheme.titleSmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.xs),
                  child: LinearProgressIndicator(
                    value: usageRatio,
                    minHeight: 5,
                    backgroundColor: AppColors.outline,
                    color:
                        usageRatio > 0.85 ? AppColors.onAir : AppColors.signal,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                ValueListenableBuilder<bool>(
                  valueListenable: widget.storageService.autoDownloadListenable,
                  builder: (context, enabled, _) => Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      value: enabled,
                      onChanged: widget.storageService.setAutoDownloadEnabled,
                      activeThumbColor: AppColors.onSignal,
                      activeTrackColor: AppColors.signal,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        'Auto-cache played episodes',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Downloads list
          Expanded(
            child: downloadedEpisodes.isEmpty
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius:
                                    BorderRadius.circular(AppRadii.lg),
                                border:
                                    Border.all(color: AppColors.outlineStrong),
                              ),
                              child: const Icon(
                                Icons.download_done_rounded,
                                size: 28,
                                color: AppColors.signal,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            Text(
                              'No Downloads',
                              style: theme.textTheme.displaySmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Download archived episodes for offline listening, or enable auto-caching above.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: downloadedEpisodes.length,
                    itemBuilder: (context, index) {
                      final downloaded = downloadedEpisodes[index];
                      final episode = Episode(
                        name: downloaded.episodeName,
                        show: downloaded.showName,
                        url: downloaded.originalUrl,
                        encodedUrl: downloaded.originalUrl,
                      );

                      return Dismissible(
                        key: Key(downloaded.episodeId),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          color: theme.colorScheme.error,
                          child: Icon(
                            Icons.delete,
                            color: theme.colorScheme.onError,
                          ),
                        ),
                        onDismissed: (_) => _deleteDownload(
                          downloaded.episodeId,
                          downloaded.episodeName,
                        ),
                        child: EpisodeListItem(
                          key: ValueKey(episode.id),
                          episode: episode,
                          playerService: widget.playerService,
                          storageService: widget.storageService,
                          onOpenPlayer: widget.onPlayEpisode,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceRaised,
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.xs),
                                  border: Border.all(color: AppColors.outline),
                                ),
                                child: Text(
                                  downloaded.formattedFileSize,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              if (downloaded.type == DownloadType.auto) ...[
                                const SizedBox(width: AppSpacing.xxs),
                                Tooltip(
                                  message: 'Keep downloaded',
                                  child: InkWell(
                                    borderRadius:
                                        BorderRadius.circular(AppRadii.pill),
                                    onTap: () =>
                                        _downloadService.downloadEpisode(
                                      episode,
                                      type: DownloadType.manual,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceRaised,
                                        borderRadius: BorderRadius.circular(
                                            AppRadii.pill),
                                        border: Border.all(
                                            color: AppColors.outline),
                                      ),
                                      child: Text(
                                        'AUTO',
                                        style: AppTypography.kicker(
                                          size: 9,
                                          letterSpacing: 0.6,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Delete download',
                                onPressed: () => _deleteDownload(
                                  downloaded.episodeId,
                                  downloaded.episodeName,
                                ),
                                color: theme.colorScheme.error,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
