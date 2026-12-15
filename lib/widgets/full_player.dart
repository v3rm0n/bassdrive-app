import 'dart:async';

import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/live_moment.dart';
import '../models/scheduled_show.dart';
import '../models/show.dart';
import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../ui/player/player_primitives.dart';
import '../ui/player/volume_control.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import '../utils/copy_link.dart';
import '../utils/platform_utils.dart';
import 'action_strip.dart';
import 'broadcast_schedule.dart';
import 'episode_download_button.dart';
import 'played_badge.dart';
import 'played_menu_item.dart';
import 'live_moments.dart';
import 'settings_sheet.dart';
import 'interactive_tile.dart';

class FullPlayer extends StatefulWidget {
  final AudioPlayerService playerService;
  final StorageService storageService;
  final DownloadService? downloadService;
  final String? liveStreamUrl;
  final String? nowPlaying;
  final bool showWordmark;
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
    this.showWordmark = true,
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
    var opened = false;
    try {
      await showBroadcastSchedule(
        context,
        schedule,
        onOpened: () {
          opened = true;
          onScheduleOpened?.call();
        },
        archiveShows: archiveShows,
        showIndex: showIndex,
        storage: storageService,
        onOpenShow: onOpenArchiveShow,
        onTuneLive:
            canTuneLive ? () => playerService.playLiveStream(liveUrl) : null,
      );
    } finally {
      if (opened) closed?.call();
    }
  }

  @override
  State<FullPlayer> createState() => _FullPlayerState();
}

class _FullPlayerState extends State<FullPlayer> {
  bool _isFavourite = false;
  Timer? _slotChange;
  Timer? _momentFeedback;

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
    _momentFeedback?.cancel();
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
    _momentFeedback?.cancel();
    setState(() {
      _momentFeedback = Timer(const Duration(seconds: 2), () {
        setState(() => _momentFeedback = null);
      });
    });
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
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: StripAction(
        tooltip: 'Sleep timer',
        icon: const Icon(Icons.bedtime),
        label: label,
        semanticsLabel: remaining == null ? 'End of episode' : null,
        color: AppColors.signal,
        onPressed: openSheet,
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
                    InteractiveTile(
                      leading: const Icon(Icons.bedtime_outlined),
                      title: Text('$minutes minutes'),
                      onTap: () => select(
                        () => service.setSleepTimer(Duration(minutes: minutes)),
                      ),
                    ),
                  if (service.currentEpisode != null && !service.isLive)
                    InteractiveTile(
                      leading: const Icon(Icons.skip_next_outlined),
                      title: const Text('End of episode'),
                      onTap: () => select(service.setSleepTimerEndOfEpisode),
                    ),
                  if (service.sleepTimerRemaining != null)
                    InteractiveTile(
                      leading: const Icon(Icons.more_time),
                      title: const Text('+5 minutes'),
                      onTap: () => select(
                        () => service
                            .extendSleepTimer(const Duration(minutes: 5)),
                      ),
                    ),
                  if (service.hasSleepTimer) ...[
                    const Divider(color: AppColors.outline),
                    InteractiveTile(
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
                      Flexible(
                          child: Text('Up Next',
                              style: AppTypography.display(size: 28))),
                      if (queue.isNotEmpty)
                        StripAction(
                          onPressed: player.clearQueue,
                          label: 'Clear',
                          icon: const Icon(Icons.clear_all),
                          color: AppColors.error,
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
                        return InteractiveTile(
                          key: ValueKey(episode.id),
                          title: Text(
                            episode.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Row(children: [
                            Flexible(
                                child: Text(episode.show,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                            EpisodePlayedBadge(
                                episode: episode,
                                storage: storage,
                                style: PlayedStyle.compact),
                          ]),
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
                          trailing:
                              ActionStrip.compact(raised: true, children: [
                            StripAction(
                              icon: const Icon(Icons.close),
                              label: 'Remove from queue',
                              onPressed: () => player.removeFromQueueAt(index),
                            ),
                          ]),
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

  Widget _menu({Episode? episode, String? link}) {
    PopupMenuItem<VoidCallback> item(
            IconData icon, String label, VoidCallback action) =>
        AppMenuItem(
            value: action,
            child: Row(children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ]));
    return PopupMenuButton<VoidCallback>(
      style: const ButtonStyle(overlayColor: InteractionLayer.transparent),
      tooltip: 'Player options',
      icon: const Icon(Icons.more_horiz, color: AppColors.textPrimary),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (episode != null)
          playedMenuItem<VoidCallback>(context, widget.storageService, episode),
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
                      episode != null ? 'Episode link copied' : 'Link copied')),
        item(
            Icons.settings_outlined,
            'Settings',
            () => showSettingsSheet(context,
                storageService: widget.storageService)),
      ],
    );
  }

  Widget _actions(Episode? episode) {
    final player = widget.playerService;
    final saved = _momentFeedback != null;
    return ActionStrip(children: [
      if (episode == null && player.isLive && player.isPlaying)
        StripAction(
          tooltip: 'Save moment',
          icon: Icon(saved ? Icons.check_rounded : Icons.bookmark_add_outlined),
          label: saved ? 'Saved' : 'Save moment',
          color: saved ? AppColors.signal : null,
          onPressed: _saveMoment,
        ),
      if (episode != null) ...[
        StripAction(
          tooltip:
              _isFavourite ? 'Remove from favourites' : 'Add to favourites',
          icon: Icon(_isFavourite ? Icons.favorite : Icons.favorite_border),
          label: _isFavourite ? 'Saved' : 'Favourite',
          selected: _isFavourite,
          onPressed: _toggleFavourite,
        ),
        if (DownloadService.isSupported)
          EpisodeDownloadButton(
              episode: episode,
              service: widget.downloadService ?? DownloadService()),
      ],
      StripAction(
        tooltip: 'Up Next',
        icon: const Icon(Icons.queue_music_rounded),
        label: 'Queue',
        count: player.queue.length,
        onPressed: _showUpNextSheet,
      ),
    ]);
  }

  Widget _switchToLive(String liveUrl) {
    return OutlinedButton.icon(
      onPressed: () => widget.playerService.playLiveStream(liveUrl),
      icon: const Icon(Icons.graphic_eq_rounded,
          size: 18, color: AppColors.onAir),
      label: const Text('Switch to live'),
      style: InteractionLayer.buttonStyle(InteractionLayer.row)
          .merge(OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        backgroundColor: AppColors.background.withValues(alpha: 0.19),
        side: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.5)),
        textStyle:
            Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 14),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(64, 34),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
      )),
    );
  }

  Widget _poster(
      PlayerViewState state, Episode? episode, double height, double top) {
    final player = widget.playerService;
    final liveUrl = widget.liveStreamUrl;
    return Stack(children: [
      SizedBox(
        height: height + top,
        width: double.infinity,
        child: PlayerHeroCover(
            name: state.coverName,
            episode: episode,
            show: widget.showIndex?.value.shows[episode?.show],
            topInset: top),
      ),
      if (episode != null)
        Positioned(
          right: 16,
          bottom: 12,
          child: EpisodePlayedBadge(
              episode: episode,
              storage: widget.storageService,
              style: PlayedStyle.poster),
        ),
      SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 6),
        child: Padding(
          padding: const EdgeInsets.only(left: 20, right: 10),
          child: Row(children: [
            if (episode != null)
              Expanded(
                  flex: 4,
                  child: Text('FROM ARCHIVE',
                      style:
                          AppTypography.kicker(color: AppColors.textPrimary)))
            else if (widget.showWordmark)
              Expanded(
                  child: ShortwaveWordmark(
                      isPlaying: state.isPlaying,
                      accent: AppColors.textPrimary)),
            if (episode != null && liveUrl != null)
              Expanded(
                flex: 5,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _switchToLive(liveUrl),
                ),
              )
            else if (player.isReconnecting)
              const Flexible(child: Text('Reconnecting…')),
            if (!widget.showWordmark && episode == null) const Spacer(),
            _menu(episode: episode, link: episode?.streamUrl ?? liveUrl),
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
                                20, scale.metadataTopSpacing, 20, 16),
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
                                  SizedBox(height: scale.actionsTopSpacing),
                                  _actions(episode),
                                  if (player.hasSleepTimer)
                                    Align(
                                        alignment: Alignment.centerRight,
                                        child: _buildSleepTimerButton(context)),
                                  if (episode == null &&
                                      widget.schedule.isNotEmpty)
                                    UpcomingBroadcast(
                                        schedule: widget.schedule,
                                        showIndex: widget.showIndex?.value,
                                        archiveShows: widget.archiveShows,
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
