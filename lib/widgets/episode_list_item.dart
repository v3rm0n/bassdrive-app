import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/listening_progress.dart';
import '../models/show.dart';
import '../services/audio_player_service.dart';
import '../services/download_service.dart';
import '../services/storage_service.dart';
import '../ui/player/player_hero_cover.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import '../utils/copy_link.dart';
import 'action_strip.dart';
import 'episode_download_button.dart';
import 'episode_play_button.dart';
import 'interactive_tile.dart';
import 'played_badge.dart';
import 'played_menu_item.dart';

// Re-export DownloadType for convenience
export '../services/download_service.dart' show DownloadType;

class EpisodeListItem extends StatefulWidget {
  final Episode episode;
  final Show? show;
  final AudioPlayerService playerService;
  final StorageService storageService;
  final VoidCallback? onOpenPlayer;
  final List<Widget>? trailingActions;
  final bool feed;
  final String? detail;
  final DownloadService? downloadService;

  /// Whether to repeat the show name under the title. Off inside a show page.
  final bool showShowName;

  const EpisodeListItem({
    super.key,
    required this.episode,
    this.show,
    required this.playerService,
    required this.storageService,
    this.onOpenPlayer,
    this.trailingActions,
    this.feed = false,
    this.detail,
    this.downloadService,
    this.showShowName = true,
  });

  @override
  State<EpisodeListItem> createState() => _EpisodeListItemState();
}

class _EpisodeListItemState extends State<EpisodeListItem> {
  ListeningProgress? _progress;
  bool _isLoading = true;
  bool _isFavourite = false;
  bool _wasCurrentEpisode = false;

  @override
  void initState() {
    super.initState();
    _wasCurrentEpisode =
        widget.playerService.currentEpisode?.id == widget.episode.id;
    if (widget.storageService.isInitialized) {
      _isFavourite = widget.storageService.isFavouriteSync(widget.episode.id);
    } else {
      _loadFavouriteStatus();
    }
    _loadProgress();
    widget.storageService.progressListenable.addListener(_loadProgress);
    widget.playerService.addListener(_onPlayerChanged);
    widget.storageService.favouritesListenable
        .addListener(_onFavouritesChanged);
  }

  void _onFavouritesChanged() {
    if (!mounted) return;
    final next = widget.storageService.isFavouriteSync(widget.episode.id);
    if (next != _isFavourite) {
      setState(() {
        _isFavourite = next;
      });
    }
  }

  @override
  void dispose() {
    widget.storageService.progressListenable.removeListener(_loadProgress);
    widget.playerService.removeListener(_onPlayerChanged);
    widget.storageService.favouritesListenable
        .removeListener(_onFavouritesChanged);
    super.dispose();
  }

  void _onPlayerChanged() {
    if (!mounted) return;
    final isCurrent =
        widget.playerService.currentEpisode?.id == widget.episode.id;
    if (!isCurrent && !_wasCurrentEpisode) {
      return;
    }
    _wasCurrentEpisode = isCurrent;
    setState(() {});
  }

  Future<void> _loadProgress() async {
    final progress = await widget.storageService.getProgress(widget.episode.id);
    if (mounted) {
      setState(() {
        _progress = progress;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadFavouriteStatus() async {
    final isFavourite =
        await widget.storageService.isFavourite(widget.episode.id);
    if (mounted) {
      setState(() {
        _isFavourite = isFavourite;
      });
    }
  }

  Future<void> _toggleFavourite() async {
    await widget.storageService.toggleFavourite(widget.episode.id);
    await _loadFavouriteStatus();
  }

  Future<void> _playEpisode() async {
    final episode = widget.episode;
    final player = widget.playerService;
    if (player.currentEpisode?.id != episode.id ||
        player.hasError ||
        player.isEpisodeRestored) {
      await player.playEpisode(episode, showEpisodes: widget.show?.episodes);
      if (!mounted || player.currentEpisode?.id != episode.id) return;
      if (player.hasError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not play this episode. Try again.')),
        );
        return;
      }
    }
    widget.onOpenPlayer?.call();
  }

  void _handleMenuAction(String action) {
    if (action == 'favourite') {
      _toggleFavourite();
      return;
    }
    if (action == 'download') {
      downloadEpisodeWithFeedback(
          context, widget.episode, widget.downloadService ?? DownloadService());
      return;
    }
    if (action == 'copy') {
      copyLink(
        context,
        widget.episode.streamUrl,
        successMessage: 'Episode link copied',
      );
      return;
    }

    final playNext = action == 'next';
    if (playNext) {
      widget.playerService.playNext(widget.episode);
    } else {
      widget.playerService.addToQueue(widget.episode);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(playNext ? 'Playing next' : 'Added to Up Next'),
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCurrentEpisode =
        widget.playerService.currentEpisode?.id == widget.episode.id;
    final isCurrentlyPlaying =
        isCurrentEpisode && widget.playerService.isPlaying;

    ListeningProgress? progress;
    if (isCurrentEpisode &&
        !widget.playerService.isEpisodeRestored &&
        widget.playerService.duration > Duration.zero) {
      progress = ListeningProgress(
        episodeId: widget.episode.id,
        episodeName: widget.episode.displayName,
        showName: widget.episode.show,
        position: widget.playerService.position,
        duration: widget.playerService.duration,
        lastPlayed: DateTime.now(),
      );
    } else {
      progress = _isLoading ? null : _progress;
    }

    // Live position replaces the checkpoint during a replay, but completion persists.
    final isCompleted = _progress?.isCompleted ?? false;
    final hasProgress =
        progress != null && progress.position > Duration.zero && !isCompleted;
    final progressPercentage =
        (progress?.duration != null && progress!.duration!.inMilliseconds > 0)
            ? progress.progressPercentage
            : 0.0;

    final episode = widget.episode;
    // Following and Favourites use a compact play menu. Show details keep
    // the full title, aired date and direct favourite and download actions.
    final isFeed = widget.feed;
    final parts = episode.show.split(' - ');
    final repeats =
        episode.title == episode.show || episode.title == parts.join(' with ');
    final title = isFeed && repeats ? parts.first : episode.title;
    final dateLabel = episode.dateLabel;
    final date = episode.date;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final aired = !widget.showShowName || date == null
        ? null
        : [
            '${weekdays[date.weekday - 1]}, ${date.day} ${Episode.monthNames[date.month - 1].substring(0, 3)} ${date.year}',
            if (episode.recordingTime != null) episode.recordingTime!,
          ].join(' · ');
    final notes = [
      if (widget.detail != null) widget.detail!,
      if (isFeed && repeats && parts.length > 1) parts.skip(1).join(' - '),
      if (widget.showShowName && !(isFeed && repeats)) episode.show,
      if (!widget.showShowName && dateLabel != null) 'Aired $dateLabel',
      if (hasProgress && progressPercentage > 0)
        '${(progressPercentage * 100).toInt()}% played',
    ];

    return Material(
      color: isCurrentEpisode ? AppColors.surface : Colors.transparent,
      child: AppInkWell(
        inset: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        onTap: _playEpisode,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            13,
            AppSpacing.xs,
            13,
          ),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isCurrentEpisode ? AppColors.signal : Colors.transparent,
                width: 3,
              ),
              bottom: const BorderSide(color: AppColors.outline),
            ),
          ),
          child: LayoutBuilder(builder: (context, bounds) {
            // Reserve room for the title beside three 48px controls. On small
            // screens the commands can sit below it without shrinking targets.
            final below = bounds.maxWidth <
                (isFeed ? 168 : 220) +
                    MediaQuery.textScalerOf(context).scale(112);
            final menu = PopupMenuButton<String>(
              style:
                  const ButtonStyle(overlayColor: InteractionLayer.transparent),
              tooltip: 'More options',
              icon: const Icon(Icons.more_vert,
                  size: 20, color: AppColors.textPrimary),
              padding: EdgeInsets.zero,
              onSelected: _handleMenuAction,
              itemBuilder: (context) => [
                if (isFeed) ...[
                  AppMenuItem(
                      value: 'favourite',
                      child: Text(_isFavourite
                          ? 'Remove from favourites'
                          : 'Add to favourites')),
                  if (DownloadService.isSupported)
                    EpisodeDownloadMenuItem(
                        episode: episode,
                        service: widget.downloadService ?? DownloadService()),
                ],
                playedMenuItem<String>(context, widget.storageService, episode),
                const AppMenuItem(value: 'next', child: Text('Play next')),
                const AppMenuItem(value: 'add', child: Text('Add to queue')),
                const AppMenuItem(
                  value: 'copy',
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, size: 20),
                      SizedBox(width: AppSpacing.sm),
                      Text('Copy link'),
                    ],
                  ),
                ),
              ],
            );
            final actions = isFeed
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    EpisodePlayButton(
                        player: widget.playerService,
                        episode: episode,
                        show: widget.show,
                        filled: true),
                    menu
                  ])
                : ActionStrip.compact(
                    raised: isCurrentEpisode,
                    children: [
                      if (widget.trailingActions != null)
                        ...widget.trailingActions!
                      else ...[
                        StripAction(
                          icon: Icon(_isFavourite
                              ? Icons.favorite
                              : Icons.favorite_border),
                          label: _isFavourite
                              ? 'Remove from favourites'
                              : 'Add to favourites',
                          selected: _isFavourite,
                          onPressed: _toggleFavourite,
                        ),
                        if (DownloadService.isSupported)
                          EpisodeDownloadButton(
                            episode: widget.episode,
                            service:
                                widget.downloadService ?? DownloadService(),
                          ),
                      ],
                      menu,
                    ],
                  );
            final metadata = Row(children: [
              PlayedOverlay(
                  badge: isCompleted
                      ? const PlayedBadge(style: PlayedStyle.cover)
                      : null,
                  child: Stack(alignment: Alignment.center, children: [
                    PlayerHeroCover(
                        name: episode.show,
                        episode: episode,
                        show: widget.show,
                        size: isFeed ? 60 : 52),
                    if (!isFeed && isCurrentlyPlaying)
                      const Icon(Icons.graphic_eq_rounded,
                          color: AppColors.signal,
                          shadows: [
                            Shadow(blurRadius: 4, color: Colors.black87)
                          ]),
                  ])),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: isCurrentEpisode
                            ? AppColors.signal
                            : isCompleted
                                ? AppColors.textSecondary
                                : AppColors.textPrimary,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        notes.join(', '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isCurrentEpisode
                              ? AppColors.textSecondary
                              : AppColors.textMuted,
                        ),
                        maxLines: widget.showShowName ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (aired != null)
                      Text(aired,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppColors.textSecondary)),
                    if (hasProgress) ...[
                      const SizedBox(height: AppSpacing.xs),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progressPercentage,
                          minHeight: 3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!below) ...[const SizedBox(width: AppSpacing.xs), actions],
            ]);
            if (!below) return metadata;
            return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  metadata,
                  const SizedBox(height: AppSpacing.xs),
                  actions,
                ]);
          }),
        ),
      ),
    );
  }
}
