import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/scheduled_show.dart';
import '../models/show.dart';
import '../screens/listening_stats_screen.dart';
import '../services/audio_player_service.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../ui/player/player_primitives.dart';
import '../ui/player/volume_control.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../utils/copy_link.dart';
import '../utils/platform_utils.dart';
import 'broadcast_schedule.dart';
import 'settings_sheet.dart';

class FullPlayer extends StatefulWidget {
  final AudioPlayerService playerService;
  final StorageService storageService;
  final DownloadService? downloadService;
  final String? liveStreamUrl;
  final String? nowPlaying;
  final List<ScheduledShow> schedule;
  final List<Show> archiveShows;
  final void Function(Episode episode)? onOpenShow;
  final void Function(Show show)? onOpenArchiveShow;

  const FullPlayer({
    super.key,
    required this.playerService,
    required this.storageService,
    required this.liveStreamUrl,
    this.downloadService,
    this.nowPlaying,
    this.schedule = const [],
    this.archiveShows = const [],
    this.onOpenShow,
    this.onOpenArchiveShow,
  });

  @override
  State<FullPlayer> createState() => _FullPlayerState();
}

class _FullPlayerState extends State<FullPlayer> {
  late DownloadService _downloadService;
  ({String episodeId, DownloadStatus status, int percent})? _shownDownload;
  bool _isFavourite = false;
  String? _loadedEpisodeId;

  @override
  void initState() {
    super.initState();
    _downloadService = widget.downloadService ?? DownloadService();
    _syncEpisodeStatus();
    widget.playerService.addListener(_syncEpisodeStatus);
    widget.storageService.favouritesListenable
        .addListener(_onFavouritesChanged);
    _downloadService.addListener(_onDownloadChanged);
  }

  @override
  void didUpdateWidget(covariant FullPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.downloadService != widget.downloadService) {
      _downloadService.removeListener(_onDownloadChanged);
      _downloadService = widget.downloadService ?? DownloadService();
      _shownDownload = null;
      _downloadService.addListener(_onDownloadChanged);
    }
  }

  @override
  void dispose() {
    widget.playerService.removeListener(_syncEpisodeStatus);
    widget.storageService.favouritesListenable
        .removeListener(_onFavouritesChanged);
    _downloadService.removeListener(_onDownloadChanged);
    super.dispose();
  }

  void _onDownloadChanged() {
    final episodeId = widget.playerService.currentEpisode?.id;
    final shown = _shownDownload;
    if (!mounted ||
        widget.playerService.isLive ||
        shown == null ||
        shown.episodeId != episodeId) {
      return;
    }

    if (_downloadService.getDownloadStatus(shown.episodeId) != shown.status ||
        (_downloadService.getDownloadProgress(shown.episodeId) * 100).floor() !=
            shown.percent) {
      setState(() {});
    }
  }

  Widget _buildDownloadButton(Episode episode) {
    final status = _downloadService.getDownloadStatus(episode.id);
    final progress = _downloadService.getDownloadProgress(episode.id);
    _shownDownload = (
      episodeId: episode.id,
      status: status,
      percent: (progress * 100).floor(),
    );

    Future<void> download() =>
        _downloadService.downloadEpisode(episode, type: DownloadType.manual);

    switch (status) {
      case DownloadStatus.notDownloaded:
        return IconButton(
          icon: const Icon(Icons.download_outlined),
          tooltip: 'Download episode',
          color: AppColors.textSecondary,
          onPressed: download,
        );
      case DownloadStatus.downloading:
        return Tooltip(
          message: 'Downloading ${(progress * 100).toInt()}%',
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2,
                  color: AppColors.signal,
                  backgroundColor: AppColors.outline,
                ),
              ),
            ),
          ),
        );
      case DownloadStatus.downloaded:
        return const IconButton(
          icon: Icon(Icons.download_done),
          tooltip: 'Downloaded',
          disabledColor: AppColors.signal,
          onPressed: null,
        );
      case DownloadStatus.error:
        return IconButton(
          icon: const Icon(Icons.error_outline),
          tooltip: 'Download failed. Retry',
          color: AppColors.error,
          onPressed: download,
        );
    }
  }

  void _onFavouritesChanged() {
    final episodeId = widget.playerService.currentEpisode?.id;
    if (episodeId == null || !mounted) return;
    final fav = widget.storageService.isFavouriteSync(episodeId);
    if (fav != _isFavourite) {
      setState(() => _isFavourite = fav);
    }
  }

  Future<void> _syncEpisodeStatus() async {
    final episodeId = widget.playerService.currentEpisode?.id;
    if (episodeId == _loadedEpisodeId) return;
    _loadedEpisodeId = episodeId;
    if (episodeId == null) {
      if (mounted) setState(() => _isFavourite = false);
      return;
    }
    final fav = await widget.storageService.isFavourite(episodeId);
    if (mounted && _loadedEpisodeId == episodeId) {
      setState(() => _isFavourite = fav);
    }
  }

  Future<void> _toggleFavourite() async {
    final episode = widget.playerService.currentEpisode;
    if (episode == null) return;
    await widget.storageService.toggleFavourite(episode.id);
    final fav = await widget.storageService.isFavourite(episode.id);
    if (mounted) {
      setState(() => _isFavourite = fav);
    }
  }

  void _showStats() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ListeningStatsScreen(
          storageService: widget.storageService,
        ),
      ),
    );
  }

  void _openBroadcastSchedule() {
    final liveStreamUrl = widget.liveStreamUrl;
    final canTuneLive = liveStreamUrl != null &&
        !(widget.playerService.isLive && widget.playerService.isPlaying);
    final followedIds = {
      for (final show in widget.archiveShows)
        if (widget.storageService.isShowFollowedSync(show.id)) show.id,
    };

    showBroadcastSchedule(
      context,
      widget.schedule,
      archiveShows: widget.archiveShows,
      followedShowIds: followedIds,
      onOpenShow: widget.onOpenArchiveShow,
      onTuneLive: canTuneLive
          ? () => widget.playerService.playLiveStream(liveStreamUrl)
          : null,
    );
  }

  Widget _buildSleepTimerButton(BuildContext context) {
    final service = widget.playerService;
    void openSheet() => _showSleepTimerSheet(context);

    if (!service.hasSleepTimer) {
      return IconButton(
        icon: const Icon(Icons.bedtime_outlined),
        tooltip: 'Sleep timer',
        onPressed: openSheet,
      );
    }

    final remaining = service.sleepTimerRemaining;
    final label = remaining == null ? 'END' : _formatSleepCountdown(remaining);
    return Tooltip(
      message: 'Sleep timer',
      child: TextButton.icon(
        onPressed: openSheet,
        icon: const Icon(Icons.bedtime, size: 16),
        label: Text(
          label,
          semanticsLabel: remaining == null ? 'End of episode' : null,
          style: const TextStyle(fontFeatures: AppTypography.tabular),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.signal,
          backgroundColor: AppColors.signalSurface,
          side: const BorderSide(color: AppColors.signal),
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        ),
      ),
    );
  }

  String _formatSleepCountdown(Duration remaining) {
    final totalSeconds =
        (remaining.inMicroseconds / Duration.microsecondsPerSecond).ceil();
    final hours = totalSeconds ~/ 3600;
    final minutes = totalSeconds ~/ 60 % 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return hours > 0
        ? '$hours:${minutes.toString().padLeft(2, '0')}:$seconds'
        : '$minutes:$seconds';
  }

  void _showSleepTimerSheet(BuildContext context) {
    final service = widget.playerService;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (context) {
        void select(VoidCallback action) {
          action();
          Navigator.pop(context);
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: ListenableBuilder(
              listenable: service,
              builder: (context, _) => Column(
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
                    child: Text(
                      'Sleep timer',
                      style: AppTypography.display(size: 28),
                    ),
                  ),
                  for (final minutes in [15, 30, 45, 60])
                    ListTile(
                      leading: const Icon(Icons.bedtime_outlined),
                      title: Text('$minutes minutes'),
                      onTap: () => select(
                        () => service.setSleepTimer(Duration(minutes: minutes)),
                      ),
                    ),
                  if (service.currentEpisode != null && !service.isLive)
                    ListTile(
                      leading: const Icon(Icons.skip_next_outlined),
                      title: const Text('End of episode'),
                      onTap: () => select(service.setSleepTimerEndOfEpisode),
                    ),
                  if (service.sleepTimerRemaining != null)
                    ListTile(
                      leading: const Icon(Icons.more_time),
                      title: const Text('+5 minutes'),
                      onTap: () => select(
                        () => service
                            .extendSleepTimer(const Duration(minutes: 5)),
                      ),
                    ),
                  if (service.hasSleepTimer) ...[
                    const Divider(color: AppColors.outline),
                    ListTile(
                      leading: const Icon(Icons.timer_off_outlined),
                      title: const Text('Turn off timer'),
                      iconColor: AppColors.error,
                      textColor: AppColors.error,
                      onTap: () => select(service.cancelSleepTimer),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handlePlayButton() async {
    final hasContent = widget.playerService.isLive ||
        widget.playerService.currentEpisode != null;

    if (!hasContent) {
      // Start live stream when nothing is playing
      final url = widget.liveStreamUrl;
      if (url != null) await widget.playerService.playLiveStream(url);
    } else {
      // Toggle play/pause when something is already loaded
      await widget.playerService.togglePlayPause();
    }
  }

  void _showUpNextSheet() {
    final player = widget.playerService;
    final storage = widget.storageService;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (context) => SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: player,
          builder: (context, _) {
            final queue = player.queue;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Up Next', style: AppTypography.display(size: 28)),
                      if (queue.isNotEmpty)
                        TextButton(
                          onPressed: player.clearQueue,
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                ),
                if (queue.isEmpty)
                  ValueListenableBuilder<EndOfEpisodeBehavior>(
                    valueListenable: storage.endOfEpisodeBehaviorListenable,
                    builder: (context, behavior, _) => ListTile(
                      title: const Text('The queue is empty'),
                      subtitle: Text('When episode ends · ${behavior.label}'),
                    ),
                  )
                else
                  Flexible(
                    child: ReorderableListView.builder(
                      shrinkWrap: true,
                      buildDefaultDragHandles: false,
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      itemCount: queue.length,
                      // The service accepts the original insertion index.
                      onReorderItem: (oldIndex, newIndex) => player.reorderQueue(
                        oldIndex,
                        newIndex > oldIndex ? newIndex + 1 : newIndex,
                      ),
                      itemBuilder: (context, index) {
                        final episode = queue[index];
                        return ListTile(
                          key: ValueKey(episode.id),
                          title: Text(
                            episode.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            episode.show,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => player.playQueuedAt(index),
                          leading: ReorderableDragStartListener(
                            index: index,
                            child: const Tooltip(
                              message: 'Reorder episode',
                              child: Icon(
                                Icons.drag_handle,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: 'Remove from queue',
                            onPressed: () => player.removeFromQueueAt(index),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.playerService,
      builder: (context, _) => _buildPlayer(context),
    );
  }

  Widget _buildPlayer(BuildContext context) {
    final viewState = PlayerViewState.fromService(
      widget.playerService,
      nowPlaying: widget.nowPlaying,
    );

    final isReadyState = !viewState.hasContent;
    final liveStreamUrl = widget.liveStreamUrl;
    final liveAvailable = liveStreamUrl != null;
    final showLiveBadge = viewState.isLive || (isReadyState && liveAvailable);
    final currentEpisode = widget.playerService.currentEpisode;
    final isArchive = currentEpisode != null && !viewState.isLive;
    final link = isArchive
        ? AudioPlayerService.normalizeStreamUrl(currentEpisode.encodedUrl)
        : liveStreamUrl;
    final onOpenShow = widget.onOpenShow;
    _shownDownload = null;

    final modeKicker = switch ((
      widget.playerService.isReconnecting,
      viewState.isLive,
      isArchive
    )) {
      (true, _, _) => 'RECONNECTING LIVE',
      (_, true, _) => 'LIVE STREAM DECK',
      (_, _, true) => 'ARCHIVE PLAYBACK',
      _ => 'BROADCAST DECK',
    };

    final queueCount = widget.playerService.queue.length;
    final compactHeader = MediaQuery.sizeOf(context).width < 460;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.sm,
                AppSpacing.xxs,
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xxs,
                children: [
                  isArchive && liveStreamUrl != null
                      ? OutlinedButton(
                          onPressed: () => widget.playerService
                              .playLiveStream(liveStreamUrl),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                            backgroundColor: AppColors.surface,
                            side: const BorderSide(
                              color: AppColors.outlineStrong,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadii.sm),
                            ),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: AppColors.onAir,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.onAirGlow,
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'Switch to live',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                              ),
                            ],
                          ),
                        )
                      : Container(
                          padding: EdgeInsets.symmetric(
                            horizontal:
                                compactHeader ? AppSpacing.xs : AppSpacing.sm,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                            border: Border.all(color: AppColors.outline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: viewState.isPlaying
                                      ? (viewState.isLive
                                          ? AppColors.onAir
                                          : AppColors.signal)
                                      : AppColors.textMuted,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  modeKicker,
                                  style: AppTypography.kicker(
                                    size: compactHeader ? 10 : 10.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                  IconButtonTheme(
                    data: compactHeader
                        ? IconButtonThemeData(
                            style: IconButton.styleFrom(
                              minimumSize: const Size(32, 38),
                              iconSize: 21,
                              padding: EdgeInsets.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          )
                        : IconButtonTheme.of(context),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildSleepTimerButton(context),
                        IconButton(
                          tooltip: 'Up Next',
                          onPressed: _showUpNextSheet,
                          icon: Badge.count(
                            count: queueCount,
                            isLabelVisible: queueCount > 0,
                            backgroundColor: AppColors.signal,
                            textColor: AppColors.onSignal,
                            child: const Icon(Icons.queue_music_rounded),
                          ),
                        ),
                        if (isArchive) ...[
                          IconButton(
                            icon: Icon(
                              _isFavourite
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              color: _isFavourite
                                  ? AppColors.signal
                                  : AppColors.textSecondary,
                            ),
                            onPressed: _toggleFavourite,
                            tooltip: _isFavourite
                                ? 'Remove from favourites'
                                : 'Add to favourites',
                          ),
                          if (DownloadService.isSupported)
                            _buildDownloadButton(currentEpisode),
                        ],
                        if (link != null)
                          IconButton(
                            icon: const Icon(Icons.share_outlined),
                            tooltip: 'Copy link',
                            onPressed: () => copyLink(
                              context,
                              link,
                              successMessage: isArchive
                                  ? 'Episode link copied'
                                  : 'Link copied',
                            ),
                          ),
                        IconButton(
                          icon: const Icon(Icons.bar_chart),
                          onPressed: _showStats,
                          tooltip: 'Listening stats',
                        ),
                        if (widget.schedule.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.calendar_month_outlined),
                            tooltip: 'Broadcast schedule',
                            onPressed: _openBroadcastSchedule,
                          ),
                        IconButton(
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => showSettingsSheet(
                            context,
                            storageService: widget.storageService,
                          ),
                          tooltip: 'Settings',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final scale = PlayerLayoutScale.forViewport(
                      constraints.maxWidth, constraints.maxHeight);
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: scale.horizontalPadding,
                          vertical: AppSpacing.sm,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: scale.maxContentWidth,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (widget.playerService.hasError)
                                  _PlaybackErrorBanner(
                                    message: widget.playerService.error ??
                                        'Playback stopped. Try again.',
                                  ),
                                PlayerHeroCover(
                                  scale: scale,
                                  isPlaying: viewState.isPlaying,
                                  isLive: viewState.isLive,
                                  badge: showLiveBadge
                                      ? LiveBadge(
                                          isPlaying: viewState.isPlaying,
                                          isReadyState: isReadyState,
                                        )
                                      : null,
                                ),
                                SizedBox(height: scale.sectionSpacing),
                                TrackMetaBlock(
                                  title: viewState.title,
                                  subtitle: isReadyState && !liveAvailable
                                      ? (DownloadService.isSupported
                                          ? 'Choose an episode from Downloads'
                                          : 'Check your connection and try again')
                                      : viewState.subtitle,
                                  detail: viewState.detail,
                                  scale: scale,
                                  onSubtitleTap: isArchive && onOpenShow != null
                                      ? () => onOpenShow(currentEpisode)
                                      : null,
                                ),
                                if (!isArchive && widget.schedule.isNotEmpty)
                                  UpcomingBroadcast(
                                    schedule: widget.schedule,
                                    onTap: _openBroadcastSchedule,
                                  ),
                                SizedBox(height: scale.sectionSpacing),
                                TimelineProgressRow(
                                  viewState: viewState,
                                  scale: scale,
                                  onSeek: widget.playerService.seek,
                                ),
                                if (!viewState.showTimeline)
                                  SizedBox(
                                    height: scale.timelineBottomSpacing,
                                  ),
                                TransportCluster(
                                  viewState: viewState,
                                  scale: scale,
                                  onPrimaryPressed:
                                      isReadyState && !liveAvailable
                                          ? null
                                          : _handlePlayButton,
                                  onSkipBack: viewState.showTimeline
                                      ? () => widget.playerService.skipBackward(
                                          const Duration(seconds: 10))
                                      : null,
                                  onSkipForward: viewState.showTimeline
                                      ? () => widget.playerService.skipForward(
                                          const Duration(seconds: 30))
                                      : null,
                                ),
                                if (PlatformUtils.supportsVolumeControl) ...[
                                  const SizedBox(height: AppSpacing.lg),
                                  SizedBox(
                                    width: 204,
                                    child: VolumeControl(
                                      playerService: widget.playerService,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaybackErrorBanner extends StatelessWidget {
  const _PlaybackErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 20),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                message,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppColors.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
