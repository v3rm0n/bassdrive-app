import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../widgets/readable_width.dart';
import '../widgets/show_list_item.dart';

class ListeningStatsScreen extends StatefulWidget {
  final StorageService storageService;

  const ListeningStatsScreen({
    super.key,
    required this.storageService,
  });

  @override
  State<ListeningStatsScreen> createState() => _ListeningStatsScreenState();
}

class _ListeningStatsScreenState extends State<ListeningStatsScreen> {
  Duration _liveStreamTime = Duration.zero;
  Duration _archivesTime = Duration.zero;
  int _completedCount = 0;
  int _inProgressCount = 0;
  List<_ShowActivity> _topShows = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final liveStreamTime =
        await widget.storageService.getLiveStreamListeningTime();
    final archivesTime = await widget.storageService.getArchivesListeningTime();
    final allProgress = await widget.storageService.getAllProgress();
    final completed =
        (await widget.storageService.getCompletedEpisodes()).toSet();
    final shows = <String, _ShowActivity>{};
    var inProgressCount = 0;

    for (final progress in allProgress.values) {
      if (progress.isCompleted) completed.add(progress.episodeId);
      final isCompleted = completed.contains(progress.episodeId);
      if (!isCompleted && progress.position > Duration.zero) inProgressCount++;

      final showName = progress.showName.trim();
      if (showName.isEmpty) continue;

      final show = shows.putIfAbsent(showName, () => _ShowActivity(showName));
      show.playedCount++;
      if (isCompleted) show.completedCount++;
    }

    final rankedShows = shows.values.toList()
      ..sort((a, b) {
        final byPlayed = b.playedCount.compareTo(a.playedCount);
        if (byPlayed != 0) return byPlayed;
        final byCompleted = b.completedCount.compareTo(a.completedCount);
        if (byCompleted != 0) return byCompleted;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    if (mounted) {
      setState(() {
        _liveStreamTime = liveStreamTime;
        _archivesTime = archivesTime;
        _completedCount = completed.length;
        _inProgressCount = inProgressCount;
        _topShows = rankedShows.take(5).toList();
        _isLoading = false;
      });
    }
  }

  Future<void> _resetStats() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset listening time?'),
        content: const Text(
          'This clears the time listened to live and archived audio.',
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
            child: const Text('Reset'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.storageService.resetListeningTime();
      await _loadStats();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Listening time reset')),
        );
      }
    }
  }

  String _formatDuration(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;

    if (days > 0) {
      return '${days}d ${hours}h ${minutes}m';
    } else if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else {
      return '${minutes}m';
    }
  }

  String _formatDurationDetailed(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours % 24;
    final minutes = duration.inMinutes % 60;
    final seconds = duration.inSeconds % 60;

    final parts = <String>[];
    if (days > 0) parts.add('${days}d');
    if (hours > 0) parts.add('${hours}h');
    if (minutes > 0) parts.add('${minutes}m');
    if (seconds > 0 || parts.isEmpty) parts.add('${seconds}s');

    return parts.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalTime = _liveStreamTime + _archivesTime;

    return ColoredBox(
      color: AppColors.background,
      child: ReadableWidth(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Listening stats'),
            actions: [
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: _resetStats,
                tooltip: 'Reset statistics',
              ),
            ],
          ),
          body: _isLoading
              ? Center(
                  child: CircularProgressIndicator(
                    color: theme.colorScheme.primary,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadStats,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(AppRadii.lg),
                          border: Border.all(color: AppColors.outlineStrong),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SESSION TELEMETRY',
                              style: AppTypography.kicker(
                                size: 10.5,
                                color: AppColors.signal,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Time listened',
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _formatDuration(totalTime),
                              style: AppTypography.display(
                                size: 72,
                                weight: FontWeight.w900,
                                height: 0.95,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceRaised,
                                borderRadius:
                                    BorderRadius.circular(AppRadii.xs),
                                border: Border.all(color: AppColors.outline),
                              ),
                              child: Text(
                                _formatDurationDetailed(totalTime),
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            _SplitBar(
                              live: _liveStreamTime,
                              archive: _archivesTime,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _buildTimeCard(
                        context,
                        icon: Icons.radio,
                        title: 'Live stream',
                        duration: _liveStreamTime,
                        color: AppColors.onAir,
                        total: totalTime,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _buildTimeCard(
                        context,
                        icon: Icons.library_music,
                        title: 'Archived shows',
                        duration: _archivesTime,
                        color: AppColors.signal,
                        total: totalTime,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'ARCHIVE ACTIVITY',
                        style: AppTypography.kicker(color: AppColors.signal),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _ArchiveActivityTile(
                              label: 'COMPLETED',
                              count: _completedCount,
                              description: 'episodes finished',
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _ArchiveActivityTile(
                              label: 'IN PROGRESS',
                              count: _inProgressCount,
                              description: 'episodes started',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _TopShowsCard(shows: _topShows),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Time counts while audio plays and is stored only on this device.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildTimeCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Duration duration,
    required Color color,
    required Duration total,
  }) {
    final theme = Theme.of(context);
    final percentage = total.inSeconds > 0
        ? (duration.inSeconds / total.inSeconds * 100).toStringAsFixed(1)
        : '0.0';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: color.withValues(alpha: 0.45)),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  _formatDurationDetailed(duration),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Text(
            _formatDuration(duration),
            style: theme.textTheme.titleMedium?.copyWith(
              fontFeatures: AppTypography.tabular,
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadii.xs),
              border: Border.all(color: AppColors.outline),
            ),
            child: Text(
              '$percentage%',
              textAlign: TextAlign.end,
              style: theme.textTheme.labelMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShowActivity {
  _ShowActivity(this.name);

  final String name;
  int playedCount = 0;
  int completedCount = 0;
}

class _ArchiveActivityTile extends StatelessWidget {
  const _ArchiveActivityTile({
    required this.label,
    required this.count,
    required this.description,
  });

  final String label;
  final int count;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.kicker(color: AppColors.signal)),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$count',
            style: AppTypography.display(size: 38, weight: FontWeight.w900),
          ),
          Text(description, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _TopShowsCard extends StatelessWidget {
  const _TopShowsCard({required this.shows});

  final List<_ShowActivity> shows;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TOP SHOWS',
              style: AppTypography.kicker(color: AppColors.signal)),
          if (shows.isEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text('No archived shows tracked yet', style: textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Play archived episodes to see your top shows here.',
              style: textTheme.bodySmall,
            ),
          ],
          for (final show in shows) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                ShowMonogram(name: show.name, size: 38),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(show.name, style: textTheme.titleMedium),
                      Text(
                        show.completedCount > 0
                            ? '${show.playedCount} played · ${show.completedCount} completed'
                            : '${show.playedCount} played',
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: show.playedCount / shows.first.playedCount,
                          minHeight: 3,
                          borderRadius: BorderRadius.circular(AppRadii.xs),
                          color: AppColors.signal,
                          backgroundColor: AppColors.outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One bar split between live and archive listening.
class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.live, required this.archive});

  final Duration live;
  final Duration archive;

  @override
  Widget build(BuildContext context) {
    final total = live.inSeconds + archive.inSeconds;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.xs),
      child: SizedBox(
        height: 12,
        child: total == 0
            ? const ColoredBox(color: AppColors.outline)
            : Row(
                children: [
                  if (live.inSeconds > 0)
                    Expanded(
                      flex: live.inSeconds,
                      child: const ColoredBox(color: AppColors.onAir),
                    ),
                  if (live.inSeconds > 0 && archive.inSeconds > 0)
                    const SizedBox(width: 2),
                  if (archive.inSeconds > 0)
                    Expanded(
                      flex: archive.inSeconds,
                      child: const ColoredBox(color: AppColors.signal),
                    ),
                ],
              ),
      ),
    );
  }
}
