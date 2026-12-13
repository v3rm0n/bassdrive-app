import 'dart:async';

import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/live_moment.dart';
import 'live_moments.dart';
import '../models/scheduled_show.dart';
import '../models/show.dart';
import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../ui/player/player_primitives.dart';
import '../ui/player/volume_control.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../utils/copy_link.dart';
import '../utils/platform_utils.dart';
import 'broadcast_schedule.dart';
import 'episode_download_button.dart';
import 'settings_sheet.dart';

class FullPlayer extends StatefulWidget {
  final AudioPlayerService playerService;
  final StorageService storageService;
  final DownloadService? downloadService;
  final String? liveStreamUrl;
  final String? nowPlaying;
  final bool inSidebar;
  final List<ScheduledShow> schedule;
  final List<Show> archiveShows;
  final ValueNotifier<ShowIndex>? showIndex;
  final VoidCallback? onScheduleOpened;
  final VoidCallback? onScheduleClosed;
  final void Function(Episode episode)? onOpenShow;
  final void Function(Show show)? onOpenArchiveShow;

  const FullPlayer({
    super.key,
    required this.playerService,
    required this.storageService,
    required this.liveStreamUrl,
    this.downloadService,
    this.nowPlaying,
    this.inSidebar = false,
    this.schedule = const [],
    this.archiveShows = const [],
    this.showIndex,
    this.onScheduleOpened,
    this.onScheduleClosed,
    this.onOpenShow,
    this.onOpenArchiveShow,
  });

  Future<void> openMoments(BuildContext context) async {
    final closed = onScheduleClosed;
    final storage = storageService;
    final player = playerService;
    final index = showIndex;
    if (index == null) return;
    onScheduleOpened?.call();
    try {
      await Navigator.push<void>(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  LiveMoments(storage: storage, player: player, index: index)));
    } finally {
      closed?.call();
    }
  }

  Future<void> openBroadcastSchedule(BuildContext context) async {
    final liveUrl = liveStreamUrl;
    final canTuneLive =
        liveUrl != null && !(playerService.isLive && playerService.isPlaying);
    final closed = onScheduleClosed;
    onScheduleOpened?.call();
    try {
      await showBroadcastSchedule(
        context,
        schedule,
        archiveShows: archiveShows,
        showIndex: showIndex,
        storage: storageService,
        onOpenShow: onOpenArchiveShow,
        onTuneLive:
            canTuneLive ? () => playerService.playLiveStream(liveUrl) : null,
      );
    } finally {
      closed?.call();
    }
  }

  @override
  State<FullPlayer> createState() => _FullPlayerState();
}

class _FullPlayerState extends State<FullPlayer> {
  bool _isFavourite = false;
  Timer? _slotChange;

  void _watchSlot() {
    _slotChange?.cancel();
    final now = DateTime.now();
    DateTime? next;
    for (final show in widget.schedule) {
      for (final boundary in [show.start, show.end]) {
        if (boundary.isAfter(now) &&
            (next == null || boundary.isBefore(next))) {
          next = boundary;
        }
      }
    }
    if (next != null) {
      _slotChange = Timer(next.difference(now), () {
        setState(() {});
        _watchSlot();
      });
    }
  }

  @override
  void didUpdateWidget(FullPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.schedule != oldWidget.schedule) _watchSlot();
  }

  String? _loadedEpisodeId;

  @override
  void initState() {
    super.initState();
    _watchSlot();
    _syncEpisodeStatus();
    widget.playerService.addListener(_syncEpisodeStatus);
    widget.storageService.favouritesListenable
        .addListener(_onFavouritesChanged);
  }

  @override
  void dispose() {
    _slotChange?.cancel();
    widget.playerService.removeListener(_syncEpisodeStatus);
    widget.storageService.favouritesListenable
        .removeListener(_onFavouritesChanged);
    super.dispose();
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

  Future<void> _saveMoment() async {
    final moment = LiveMoment.capture(
        DateTime.now(),
        widget.playerService.liveNowPlaying ?? widget.nowPlaying,
        widget.schedule);
    final storage = widget.storageService;
    try {
      await storage.saveMoment(moment);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save moment')));
      }
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: const Text('Moment saved'),
          action: SnackBarAction(
              label: 'Add note',
              onPressed: () {
                if (mounted) editNote(context, storage, moment);
              })));
  }

  Widget _buildSleepTimerButton(BuildContext context) {
    final service = widget.playerService;
    void openSheet() => _showSleepTimerSheet(context);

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
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.md),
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
                      onReorderItem: (oldIndex, newIndex) =>
                          player.reorderQueue(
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

  Widget _menu({required bool archive, String? link}) {
    PopupMenuItem<VoidCallback> item(
            IconData icon, String label, VoidCallback action) =>
        PopupMenuItem(
            value: action,
            child: Row(children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ]));
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Player options',
      icon: const Icon(Icons.more_horiz, color: AppColors.textPrimary),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (widget.showIndex != null)
          item(Icons.bookmarks_outlined, 'Saved moments',
              () => widget.openMoments(context)),
        item(Icons.bedtime_outlined, 'Sleep timer',
            () => _showSleepTimerSheet(context)),
        if (widget.schedule.isNotEmpty)
          item(Icons.calendar_month_outlined, 'Broadcast schedule',
              () => widget.openBroadcastSchedule(context)),
        if (link != null)
          item(
              Icons.share_outlined,
              'Copy link',
              () => copyLink(context, link,
                  successMessage:
                      archive ? 'Episode link copied' : 'Link copied')),
        item(
            Icons.settings_outlined,
            'Settings',
            () => showSettingsSheet(context,
                storageService: widget.storageService)),
      ],
    );
  }

  Widget _queueButton() {
    final count = widget.playerService.queue.length;
    return Tooltip(
        message: 'Up Next',
        child: OutlinedButton.icon(
          onPressed: _showUpNextSheet,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: AppColors.textPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            side: const BorderSide(color: AppColors.outlineStrong),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.md)),
          ),
          icon: Badge.count(
              count: count,
              isLabelVisible: count > 0,
              backgroundColor: AppColors.signal,
              textColor: AppColors.onSignal,
              child: const Icon(Icons.queue_music_rounded)),
          label: const Text('Queue'),
        ));
  }

  Widget _actions(Episode? episode) {
    final player = widget.playerService;
    if (episode == null) {
      return Row(children: [
        if (player.isLive && player.isPlaying) ...[
          Expanded(
              child: Tooltip(
                  message: 'Save moment',
                  child: FilledButton.icon(
                    onPressed: _saveMoment,
                    style: FilledButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        backgroundColor: AppColors.surface,
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadii.md))),
                    icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                    label: const Text('Save moment'),
                  ))),
          const SizedBox(width: 10),
        ],
        _queueButton(),
      ]);
    }
    return LayoutBuilder(builder: (context, bounds) {
      final labels = bounds.maxWidth >= 326 &&
          MediaQuery.textScalerOf(context).scale(14) <= 15;
      final heart = Icon(_isFavourite ? Icons.favorite : Icons.favorite_border,
          color: _isFavourite ? AppColors.signal : AppColors.textPrimary);
      final tooltip =
          _isFavourite ? 'Remove from favourites' : 'Add to favourites';
      return Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (labels)
            Tooltip(
                message: tooltip,
                child: TextButton.icon(
                    style: TextButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        padding: const EdgeInsets.symmetric(horizontal: 4)),
                    onPressed: _toggleFavourite,
                    icon: heart,
                    label: Text(_isFavourite ? 'Saved' : 'Favourite')))
          else
            IconButton(
                tooltip: tooltip, onPressed: _toggleFavourite, icon: heart),
          if (DownloadService.isSupported)
            EpisodeDownloadButton(
                episode: episode,
                service: widget.downloadService ?? DownloadService(),
                showLabel: labels,
                idleColor: AppColors.textPrimary),
          _queueButton(),
        ],
      );
    });
  }

  Widget _poster(
      PlayerViewState state, Episode? episode, double height, double top) {
    final player = widget.playerService;
    final liveUrl = widget.liveStreamUrl;
    return Stack(children: [
      SizedBox(
        height: height + top,
        width: double.infinity,
        child: PlayerHeroCover(name: state.coverName, topInset: top),
      ),
      SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 6),
        child: Padding(
          padding: const EdgeInsets.only(left: 20, right: 10),
          child: Row(children: [
            if (episode != null)
              Expanded(
                  child: Text('FROM ARCHIVE',
                      style:
                          AppTypography.kicker(color: AppColors.textPrimary)))
            else if (!widget.inSidebar)
              Expanded(
                  child: ShortwaveWordmark(
                      isPlaying: state.isPlaying,
                      accent: AppColors.textPrimary)),
            if (episode != null && liveUrl != null)
              Flexible(
                  child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.background,
                    foregroundColor: AppColors.textPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 12)),
                onPressed: () => player.playLiveStream(liveUrl),
                child: const Text('Switch to live'),
              ))
            else if (player.isReconnecting)
              const Flexible(child: Text('Reconnecting…')),
            if (widget.inSidebar && episode == null) const Spacer(),
            _menu(
                archive: episode != null, link: episode?.streamUrl ?? liveUrl),
          ]),
        ),
      ),
    ]);
  }

  String? _detail(BuildContext context, PlayerViewState state) {
    final slot = state.slot;
    if (slot == null) return state.detail;
    String time(DateTime at) =>
        TimeOfDay.fromDateTime(at.toLocal()).format(context);
    return [
      '${time(slot.start)} — ${time(slot.end)}',
      if (slot.location != null) slot.location,
    ].join('   /   ').toUpperCase();
  }

  Widget _buildPlayer(BuildContext context) {
    final player = widget.playerService;
    final now = DateTime.now();
    final slot = widget.schedule
        .where((s) => !s.start.isAfter(now) && s.end.isAfter(now))
        .firstOrNull;
    final state = PlayerViewState.fromService(player,
        nowPlaying: widget.nowPlaying, slot: slot);
    final episode = state.isLive ? null : player.currentEpisode;
    final liveUrl = widget.liveStreamUrl;
    final subtitle = liveUrl == null && !state.hasContent
        ? (DownloadService.isSupported
            ? 'Choose an episode from Downloads'
            : 'Check your connection and try again')
        : state.subtitle;

    return Scaffold(
      body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width.clamp(0.0, 620.0)),
            child: LayoutBuilder(builder: (context, bounds) {
              final top = MediaQuery.paddingOf(context).top;
              final scale = PlayerLayoutScale.forViewport(
                  bounds.maxWidth, bounds.maxHeight - top);
              final compact = scale.compact;
              final artHeight = scale.posterHeight(archive: episode != null);
              final transport = TransportCluster(
                viewState: state,
                scale: scale,
                onPrimaryPressed: !state.hasContent && liveUrl == null
                    ? null
                    : _handlePlayButton,
                onSkipBack: () =>
                    player.skipBackward(const Duration(seconds: 10)),
                onSkipForward: () =>
                    player.skipForward(const Duration(seconds: 10)),
              );
              return SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _poster(state, episode, artHeight, top),
                      SafeArea(
                          top: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                                20, compact ? 4 : 12, 20, 16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (player.hasError)
                                    _PlaybackErrorBanner(
                                        message: player.error ??
                                            'Playback stopped. Try again.'),
                                  TrackMetaBlock(
                                    title: state.title,
                                    subtitle: subtitle,
                                    detail: _detail(context, state),
                                    transport:
                                        episode == null ? transport : null,
                                    onSubtitleTap: episode != null &&
                                            widget.onOpenShow != null
                                        ? () => widget.onOpenShow!(episode)
                                        : null,
                                  ),
                                  if (episode != null) ...[
                                    TimelineProgressRow(
                                        viewState: state,
                                        scale: scale,
                                        onSeek: player.seek),
                                    Center(
                                        child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: transport)),
                                  ],
                                  SizedBox(height: compact ? 10 : 20),
                                  _actions(episode),
                                  if (player.hasSleepTimer)
                                    Align(
                                        alignment: Alignment.centerRight,
                                        child: _buildSleepTimerButton(context)),
                                  if (episode == null &&
                                      widget.schedule.isNotEmpty)
                                    UpcomingBroadcast(
                                        schedule: widget.schedule,
                                        archiveShows: widget.showIndex?.value
                                                .shows.values ??
                                            widget.archiveShows,
                                        onTap: () => widget
                                            .openBroadcastSchedule(context)),
                                  if (PlatformUtils.supportsVolumeControl) ...[
                                    const SizedBox(height: 12),
                                    VolumeControl(playerService: player),
                                  ],
                                ]),
                          )),
                    ]),
              );
            }),
          )),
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
