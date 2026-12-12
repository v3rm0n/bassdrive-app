import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/archive_day.dart';
import '../models/episode.dart';
import '../models/listening_progress.dart';
import '../models/show.dart';
import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../widgets/archive_retry.dart';
import '../widgets/episode_list_item.dart';
import '../widgets/show_list_item.dart';
import 'show_detail_screen.dart';

class ArchiveScreen extends StatefulWidget {
  final Map<String, ArchiveDay> archive;
  final ShowIndex? showIndex;
  final List<String>? availableDays;
  final DateTime Function() now;
  final int generation;
  final ValueChanged<Show>? onOpenShow;
  final Set<String> loadingDays;
  final Set<String> failedDays;
  final AudioPlayerService playerService;
  final StorageService storageService;
  final VoidCallback? onPlayEpisode;
  final Future<void> Function(String day)? onRequestDay;
  final Future<void> Function()? onRequestAllDays;
  final Future<void> Function({String? activeDay, bool loadAllDays})? onRefresh;
  const ArchiveScreen({
    super.key,
    required this.archive,
    this.showIndex,
    this.availableDays,
    this.now = DateTime.now,
    this.generation = 0,
    this.onOpenShow,
    this.loadingDays = const {},
    this.failedDays = const {},
    required this.playerService,
    required this.storageService,
    this.onPlayEpisode,
    this.onRequestDay,
    this.onRequestAllDays,
    this.onRefresh,
  });

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen>
    with TickerProviderStateMixin {
  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  late TabController _tabController;
  late Future<List<ListeningProgress>> _recentProgress;
  late ShowIndex _index;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isSearching = false;
  int? _lastRequestedTabIndex;

  List<String> get _days =>
      widget.availableDays ?? widget.archive.keys.toList();

  @override
  void initState() {
    super.initState();
    _tabController = _createTabController(_days);
    _tabController.addListener(_onTabChanged);
    _index = widget.showIndex ?? ShowIndex(widget.archive);
    _recentProgress = widget.storageService.getRecentProgress(limit: 10);
    widget.storageService.progressListenable
        .addListener(_refreshRecentProgress);
    widget.storageService.followedShowsListenable
        .addListener(_refreshFollowedShows);
    _scheduleActiveTabRequest();
  }

  @override
  void didUpdateWidget(ArchiveScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storageService != widget.storageService) {
      oldWidget.storageService.progressListenable
          .removeListener(_refreshRecentProgress);
      oldWidget.storageService.followedShowsListenable
          .removeListener(_refreshFollowedShows);
      widget.storageService.progressListenable
          .addListener(_refreshRecentProgress);
      widget.storageService.followedShowsListenable
          .addListener(_refreshFollowedShows);
      _recentProgress = widget.storageService.getRecentProgress(limit: 10);
    }
    if (oldWidget.archive != widget.archive) {
      _index = widget.showIndex ?? ShowIndex(widget.archive);
    }

    final oldDays = oldWidget.availableDays ?? oldWidget.archive.keys.toList();
    final days = _days;
    if (!listEquals(oldDays, days)) {
      final oldIndex = _tabController.index;
      final newIndex =
          oldIndex == 0 ? 0 : days.indexOf(oldDays[oldIndex - 1]) + 1;
      _tabController.removeListener(_onTabChanged);
      _tabController.dispose();
      _tabController = _createTabController(
        days,
        selectedIndex: oldIndex == 0 || newIndex > 0 ? newIndex : null,
      );
      _tabController.addListener(_onTabChanged);
      _lastRequestedTabIndex = null;
      _scheduleActiveTabRequest();
    } else if (oldWidget.onRequestAllDays == null &&
        widget.onRequestAllDays != null &&
        (_isSearching || _tabController.index == 0)) {
      // A sync may have added follows while this tab was offstage.
      _scheduleActiveTabRequest();
    } else if (oldWidget.generation != widget.generation ||
        (oldWidget.archive.isNotEmpty && widget.archive.isEmpty)) {
      _lastRequestedTabIndex = null;
      _scheduleActiveTabRequest();
    }
  }

  void _scheduleActiveTabRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _requestActiveTabData();
    });
  }

  void _onTabChanged() {
    if (_tabController.index == _lastRequestedTabIndex) return;
    _requestActiveTabData();
  }

  void _requestActiveTabData() {
    if (_isSearching) {
      widget.onRequestAllDays?.call();
      return;
    }
    _lastRequestedTabIndex = _tabController.index;
    if (_tabController.index == 0) {
      widget.storageService.getFollowedShowIds().then((ids) {
        if (mounted && ids.isNotEmpty) {
          widget.onRequestAllDays?.call();
        }
      });
      return;
    }
    final dayIndex = _tabController.index - 1;
    if (dayIndex >= 0 && dayIndex < _days.length) {
      widget.onRequestDay?.call(_days[dayIndex]);
    }
  }

  TabController _createTabController(List<String> days, {int? selectedIndex}) {
    final today = _weekdays[widget.now().weekday - 1];
    final todayIndex = days.indexOf(today);
    final defaultIndex =
        days.isEmpty ? 0 : (todayIndex < 0 ? 1 : todayIndex + 1);
    return TabController(
      length: days.length + 1,
      vsync: this,
      initialIndex: selectedIndex ?? defaultIndex,
    );
  }

  @override
  void dispose() {
    widget.storageService.progressListenable
        .removeListener(_refreshRecentProgress);
    widget.storageService.followedShowsListenable
        .removeListener(_refreshFollowedShows);
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _refreshRecentProgress() {
    setState(() {
      _recentProgress = widget.storageService.getRecentProgress(limit: 10);
    });
  }

  void _refreshFollowedShows() {
    setState(() {});
    if (_tabController.index == 0 && !_isSearching) _requestActiveTabData();
  }

  bool get _hasMissingDays =>
      widget.loadingDays.isEmpty &&
      widget.failedDays.any((day) => !widget.archive.containsKey(day));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = _days;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Archive'),
        bottom: _isSearching
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  const Tab(text: 'Following', height: 44),
                  for (final day in days)
                    Tab(text: day.substring(0, 3), height: 44),
                ],
              ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            decoration: const BoxDecoration(
              color: AppColors.background,
              border: Border(bottom: BorderSide(color: AppColors.outline)),
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search shows and episodes',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear search',
                        onPressed: () {
                          setState(() {
                            _searchController.clear();
                            _searchQuery = '';
                            _isSearching = false;
                          });
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                  _isSearching = value.isNotEmpty;
                });
                if (value.isNotEmpty) {
                  widget.onRequestAllDays?.call();
                }
              },
            ),
          ),
          FutureBuilder<List<ListeningProgress>>(
            key: ObjectKey(widget.storageService),
            future: _recentProgress,
            builder: (context, snapshot) {
              if (_isSearching) return const SizedBox.shrink();

              final unfinished = (snapshot.data ?? const <ListeningProgress>[])
                  .where((p) => !p.isCompleted && p.position > Duration.zero)
                  .toList();
              if (unfinished.isEmpty) return const SizedBox.shrink();

              return _buildContinueListening(unfinished);
            },
          ),
          Expanded(
            child: _isSearching
                ? _buildSearchResults(theme)
                : _buildSchedule(days, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildContinueListening(List<ListeningProgress> progress) {
    final cardHeight = 48 + MediaQuery.textScalerOf(context).scale(52);
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.outline)),
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              'CONTINUE LISTENING',
              style: AppTypography.kicker(color: AppColors.signal),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            height: cardHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: progress.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(width: AppSpacing.xs),
              itemBuilder: (context, index) {
                final item = progress[index];
                final episode = _index.episodes[item.episodeId] ??
                    Episode(
                      name: item.episodeName,
                      show: item.showName,
                      url: item.episodeId,
                      encodedUrl: item.episodeId,
                    );
                return _ContinueListeningCard(
                  episode: episode,
                  progress: item,
                  onTap: () {
                    widget.playerService.playEpisode(episode);
                    widget.onPlayEpisode?.call();
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchedule(List<String> days, ThemeData theme) {
    return TabBarView(
      key: ObjectKey(_tabController),
      controller: _tabController,
      children: [
        _buildFollowing(theme),
        for (final day in days) _buildDay(day, theme),
      ],
    );
  }

  Widget _buildDay(String day, ThemeData theme) {
    final archiveDay = widget.archive[day];
    if (archiveDay == null) {
      if (widget.failedDays.contains(day)) {
        return _buildEmptyArchive(
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Could not load $day archive',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                ElevatedButton.icon(
                  onPressed: () => widget.onRequestDay?.call(day),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
          activeDay: day,
        );
      }
      return const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      );
    }

    final shows = archiveDay.shows;
    if (shows.isEmpty) {
      return _buildEmptyArchive(
        Text('No shows on $day', style: theme.textTheme.bodyLarge),
        activeDay: day,
      );
    }

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 8,
          ),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              bottom: BorderSide(color: AppColors.outline),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                day.toUpperCase(),
                style: AppTypography.kicker(
                  size: 10.5,
                  color: AppColors.signal,
                ),
              ),
              Text(
                '${shows.length} ${shows.length == 1 ? 'SHOW' : 'SHOWS'}',
                style: AppTypography.kicker(
                  size: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _withRefresh(
            ListView.builder(
              physics: widget.onRefresh == null
                  ? null
                  : const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: shows.length,
              itemBuilder: (context, index) => _buildShowRow(shows[index]),
            ),
            activeDay: day,
          ),
        ),
      ],
    );
  }

  Widget _withRefresh(
    Widget child, {
    String? activeDay,
    bool loadAllDays = false,
  }) {
    final onRefresh = widget.onRefresh;
    if (onRefresh == null) return child;
    return RefreshIndicator(
      onRefresh: () => onRefresh(
        activeDay: activeDay,
        loadAllDays: loadAllDays,
      ),
      child: child,
    );
  }

  Widget _buildEmptyArchive(
    Widget child, {
    String? activeDay,
    bool loadAllDays = false,
  }) {
    final content = Center(child: child);
    if (widget.onRefresh == null) return content;

    return _withRefresh(
      CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(hasScrollBody: false, child: content),
        ],
      ),
      activeDay: activeDay,
      loadAllDays: loadAllDays,
    );
  }

  Widget _buildFollowing(ThemeData theme) {
    final shows = <String, Show>{};
    final episodes = <String, Episode>{};
    for (final show in _index.shows.values) {
      if (!widget.storageService.isShowFollowedSync(show.id)) continue;
      shows[show.id] = show;
      for (final episode in show.episodes) {
        episodes[episode.id] = episode;
      }
    }
    final isLoadingMore = widget.loadingDays.isNotEmpty;
    if (shows.isEmpty) {
      if (_hasMissingDays) {
        return ArchiveRetry(onRetry: widget.onRequestAllDays, empty: true);
      }
      if (isLoadingMore) {
        return const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        );
      }
      return _buildEmptyArchive(
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.podcasts_rounded, color: AppColors.signal),
              const SizedBox(height: AppSpacing.sm),
              Text('No followed shows yet', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tap Follow on any show to see its latest episodes here.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        loadAllDays: true,
      );
    }

    final followedShows = shows.values.toList();
    final latestEpisodes = episodes.values.toList()..sort(Episode.newestFirst);
    return Column(
      children: [
        if (_hasMissingDays) ArchiveRetry(onRetry: widget.onRequestAllDays),
        if (isLoadingMore) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: _withRefresh(
            ListView.builder(
              physics: widget.onRefresh == null
                  ? null
                  : const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              itemCount: latestEpisodes.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return SizedBox(
                    height: 32 + MediaQuery.textScalerOf(context).scale(20),
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                      itemCount: followedShows.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(width: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final show = followedShows[index];
                        return Center(
                          child: ActionChip(
                            label: Text(show.name),
                            onPressed: () => _openShow(show),
                          ),
                        );
                      },
                    ),
                  );
                }
                if (index == 1) {
                  return _buildSectionHeader('LATEST FROM YOUR SHOWS');
                }
                return _buildEpisodeRow(latestEpisodes[index - 2]);
              },
            ),
            loadAllDays: true,
          ),
        ),
      ],
    );
  }

  Widget _buildSearchResults(ThemeData theme) {
    final query = _searchQuery.toLowerCase();
    final shows = [
      for (final show in _index.shows.values)
        if (show.name.toLowerCase().contains(query))
          MapEntry(_index.days[show.id]!.join(', '), show),
    ];
    final episodes = _index.episodes.values
        .where(
          (episode) =>
              episode.name.toLowerCase().contains(query) ||
              episode.title.toLowerCase().contains(query),
        )
        .toList()
      ..sort(Episode.newestFirst);
    final isLoadingMore = widget.loadingDays.isNotEmpty;
    if (shows.isEmpty && episodes.isEmpty) {
      if (_hasMissingDays) {
        return ArchiveRetry(onRetry: widget.onRequestAllDays, empty: true);
      }
      if (isLoadingMore) {
        return const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            'No shows or episodes match "$_searchQuery"',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_hasMissingDays) ArchiveRetry(onRetry: widget.onRequestAllDays),
        if (isLoadingMore) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            itemCount: shows.length + episodes.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _buildSectionHeader('SHOWS', count: shows.length);
              }
              if (index <= shows.length) {
                final entry = shows[index - 1];
                return _buildShowRow(entry.value, dayLabel: entry.key);
              }
              if (index == shows.length + 1) {
                return _buildSectionHeader('EPISODES', count: episodes.length);
              }
              return _buildEpisodeRow(episodes[index - shows.length - 2]);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String label, {int? count}) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.outline)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTypography.kicker(color: AppColors.signal)),
          if (count != null)
            Text(
              '$count',
              style: AppTypography.kicker(color: AppColors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _buildEpisodeRow(Episode episode) {
    return EpisodeListItem(
      key: ValueKey(episode.id),
      episode: episode,
      show: _index.shows[episode.show],
      playerService: widget.playerService,
      storageService: widget.storageService,
      onOpenPlayer: widget.onPlayEpisode,
      showShowName: true,
    );
  }

  Widget _buildShowRow(Show show, {String? dayLabel}) {
    return ShowListItem(
      show: show,
      dayLabel: dayLabel,
      isFollowed: widget.storageService.isShowFollowedSync(show.id),
      onToggleFollow: () => widget.storageService.toggleFollowShow(show.id),
      onTap: () => _openShow(show),
    );
  }

  void _openShow(Show show) {
    show = _index.shows[show.id] ?? show;
    if (widget.onOpenShow != null) {
      widget.onOpenShow!(show);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ShowDetailScreen(
          show: show,
          playerService: widget.playerService,
          storageService: widget.storageService,
          onPlayEpisode: widget.onPlayEpisode,
        ),
      ),
    );
  }
}

class _ContinueListeningCard extends StatelessWidget {
  const _ContinueListeningCard({
    required this.episode,
    required this.progress,
    required this.onTap,
  });

  final Episode episode;
  final ListeningProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final progressLabel = (progress.duration ?? Duration.zero) > Duration.zero
        ? '${progress.formattedPosition} / ${progress.formattedDuration}'
        : progress.formattedPosition;

    return SizedBox(
      width: 236,
      child: Material(
        color: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.md)),
          side: BorderSide(color: AppColors.outlineStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  episode.show.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.kicker(
                      size: 10, color: AppColors.textSecondary),
                ),
                Text(
                  episode.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
                Text(
                  progressLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall,
                ),
                LinearProgressIndicator(
                  value: progress.progressPercentage,
                  minHeight: 3,
                  color: AppColors.signal,
                  backgroundColor: AppColors.outline,
                  borderRadius:
                      const BorderRadius.all(Radius.circular(AppRadii.xs)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
