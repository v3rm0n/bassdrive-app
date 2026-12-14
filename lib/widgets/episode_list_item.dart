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

// Re-export DownloadType for convenience
export '../services/download_service.dart' show DownloadType;

class EpisodeListItem extends StatefulWidget {
  final Episode episode;
  final Show? show;
  final AudioPlayerService playerService;
  final StorageService storageService;
  final VoidCallback? onOpenPlayer;
  final Widget? trailing;
  final bool withArtwork;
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
    this.trailing,
    this.withArtwork = false,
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
      downloadEpisodeWithFeedback(context, widget.episode,
          widget.downloadService ?? DownloadService());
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

  Widget _leading({
    required bool isCurrentEpisode,
    required bool isPlaying,
    required bool isCompleted,
  }) {
    final date = widget.episode.date;
    final Widget child;
    if (isPlaying) {
      child = const Icon(Icons.graphic_eq_rounded, color: AppColors.signal);
    } else if (date != null) {
      child = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${date.day}',
            style: AppTypography.display(
              size: 22,
              height: 0.95,
              color: isCurrentEpisode
                  ? AppColors.signal
                  : (isCompleted ? AppColors.textMuted : AppColors.textPrimary),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${Episode.monthNames[date.month - 1].substring(0, 3).toUpperCase()} '
            "'${(date.year % 100).toString().padLeft(2, '0')}",
            style: AppTypography.kicker(
              size: 9.5,
              letterSpacing: 0.5,
              color: isCurrentEpisode ? AppColors.signal : AppColors.textMuted,
            ),
          ),
        ],
      );
    } else {
      child = Icon(
        Icons.music_note_rounded,
        color: isCurrentEpisode ? AppColors.signal : AppColors.textMuted,
      );
    }

    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: isCurrentEpisode
            ? AppColors.signalSurface
            : AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(
          color: isCurrentEpisode ? AppColors.signal : AppColors.outline,
        ),
      ),
      child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: child)),
    );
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

    final isCompleted = progress?.isCompleted ?? false;
    final hasProgress =
        progress != null && progress.position > Duration.zero && !isCompleted;
    final progressPercentage =
        (progress?.duration != null && progress!.duration!.inMilliseconds > 0)
            ? progress.progressPercentage
            : 0.0;

    final episode = widget.episode;
    final withArtwork = widget.withArtwork;
    final parts = episode.show.split(' - ');
    final repeats =
        episode.title == episode.show || episode.title == parts.join(' with ');
    final title = withArtwork && repeats ? parts.first : episode.title;
    final dateLabel = episode.dateLabel;
    final date = episode.date;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final aired = !withArtwork || date == null
        ? null
        : [
            '${weekdays[date.weekday - 1]}, ${date.day} ${Episode.monthNames[date.month - 1].substring(0, 3)} ${date.year}',
            if (episode.recordingTime != null) episode.recordingTime!,
          ].join(' · ');
    final notes = [
      if (widget.detail != null) widget.detail!,
      if (withArtwork && repeats && parts.length > 1) parts.skip(1).join(' - '),
      if (widget.showShowName && !(withArtwork && repeats)) episode.show,
      if (!widget.showShowName && dateLabel != null) 'Aired $dateLabel',
      if (isCompleted) 'Played',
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
                (withArtwork ? 168 : 220) +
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
                if (withArtwork) ...[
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
            final actions = withArtwork
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    EpisodePlayButton(
                        player: widget.playerService,
                        episode: episode,
                        show: widget.show,
                        filled: true),
                    menu
                  ])
                : widget.trailing ??
                    ActionStrip.compact(
                      raised: isCurrentEpisode,
                      children: [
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
                        menu,
                      ],
                    );
            final metadata = Row(children: [
              if (withArtwork)
                PlayerHeroCover(name: episode.show, size: 60)
              else
                _leading(
                  isCurrentEpisode: isCurrentEpisode,
                  isPlaying: isCurrentlyPlaying,
                  isCompleted: isCompleted,
                ),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (withArtwork && aired != null)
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
