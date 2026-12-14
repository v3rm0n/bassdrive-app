import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../models/archive_day.dart';
import '../models/episode.dart';
import '../models/listening_progress.dart';
import '../models/show.dart';
import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';
import '../ui/player/player_hero_cover.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import '../widgets/action_strip.dart';
import '../widgets/archive_retry.dart';
import '../widgets/episode_list_item.dart';
import '../widgets/listenable_selector.dart';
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
  String? _selectedShowId;
  String _searchQuery = '';
  bool _isSearching = false;
  bool _searchOpen = false;
  static const _latestTab = 1;
  static const _firstDayTab = 2;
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
      final newIndex = oldIndex < _firstDayTab
          ? oldIndex
          : days.indexOf(oldDays[oldIndex - _firstDayTab]) + _firstDayTab;
      _tabController.removeListener(_onTabChanged);
      _tabController.dispose();
      _tabController = _createTabController(
        days,
        selectedIndex: oldIndex < _firstDayTab || newIndex >= _firstDayTab
            ? newIndex
            : null,
      );
      _tabController.addListener(_onTabChanged);
      _lastRequestedTabIndex = null;
      _scheduleActiveTabRequest();
    } else if (oldWidget.onRequestAllDays == null &&
        widget.onRequestAllDays != null &&
        (_isSearching || _tabController.index < _firstDayTab)) {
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
    _lastRequestedTabIndex = _tabController.index;
    if (_isSearching || _tabController.index == _latestTab) {
      widget.onRequestAllDays?.call();
      return;
    }
    if (_tabController.index == 0) {
      widget.storageService.getFollowedShowIds().then((ids) {
        if (mounted && ids.isNotEmpty) {
          widget.onRequestAllDays?.call();
        }
      });
      return;
    }
    final dayIndex = _tabController.index - _firstDayTab;
    if (dayIndex >= 0 && dayIndex < _days.length) {
      widget.onRequestDay?.call(_days[dayIndex]);
    }
  }

  TabController _createTabController(List<String> days, {int? selectedIndex}) {
    final today = _weekdays[widget.now().weekday - 1];
    final todayIndex = days.indexOf(today);
    final defaultIndex = days.isEmpty
        ? 0
        : (todayIndex < 0 ? _firstDayTab : todayIndex + _firstDayTab);
    return TabController(
      length: days.length + _firstDayTab,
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
    setState(() {
      final id = _selectedShowId;
      if (id != null && !widget.storageService.isShowFollowedSync(id)) {
        _selectedShowId = null;
      }
    });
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
        toolbarHeight: 70,
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                    hintText: 'Search shows and episodes',
                    prefixIcon: Icon(Icons.search)),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                    _isSearching = value.isNotEmpty;
                  });
                  if (_isSearching) widget.onRequestAllDays?.call();
                },
              )
            : Text('ARCHIVE',
                style:
                    AppTypography.display(size: 38, weight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Clear search' : 'Search shows and episodes',
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                _searchController.clear();
                _searchQuery = '';
                _isSearching = false;
              });
              if (!_searchOpen) _requestActiveTabData();
            },
          ),
          const SizedBox(width: 8),
        ],
        bottom: _searchOpen
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelStyle: theme.textTheme.labelLarge,
                unselectedLabelStyle: theme.textTheme.labelLarge,
                labelColor: AppColors.signal,
                labelPadding: EdgeInsets.zero,
                indicatorPadding: const EdgeInsets.symmetric(horizontal: 10),
                tabs: [
                  for (final name in [
                    'Following',
                    'Latest',
                    for (final day in days) day.substring(0, 3)
                  ])
                    Builder(
                        builder: (context) => InteractionLayer(
                              focused: Focus.of(context).hasPrimaryFocus,
                              inset: const EdgeInsets.symmetric(
                                  horizontal: 2, vertical: 3),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                child: Tab(text: name, height: 44),
                              ),
                            )),
                ],
              ),
      ),
      body: Column(
        children: [
          FutureBuilder<List<ListeningProgress>>(
            key: ObjectKey(widget.storageService),
            future: _recentProgress,
            builder: (context, snapshot) {
              if (_searchOpen || MediaQuery.sizeOf(context).height < 460) {
                return const SizedBox.shrink();
              }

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
    final cardHeight = 40 + MediaQuery.textScalerOf(context).scale(46);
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
        Builder(builder: (_) => _buildLatest()),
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
                StripAction(
                  onPressed: () => widget.onRequestDay?.call(day),
                  icon: const Icon(Icons.refresh),
                  label: 'Try again',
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

  Widget _buildLatest() {
    final episodes = _index.latest;
    final loading = widget.loadingDays.isNotEmpty;
    if (episodes.isEmpty) {
      if (loading) return const Center(child: CircularProgressIndicator());
      if (_hasMissingDays) {
        return ArchiveRetry(onRetry: widget.onRequestAllDays, empty: true);
      }
      return _buildEmptyArchive(const Text('No recorded sets yet'),
          loadAllDays: true);
    }
    return Column(children: [
      if (loading) const LinearProgressIndicator(minHeight: 2),
      if (_hasMissingDays) ArchiveRetry(onRetry: widget.onRequestAllDays),
      Expanded(
          child: _withRefresh(
        ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: episodes.length,
          itemBuilder: (context, index) {
            final episode = episodes[index];
            final show = _index.shows[episode.show] ??
                Show(name: episode.show, episodes: [episode]);
            return ShowListItem(
              key: ValueKey(episode.id),
              show: show,
              recording: episode,
              onTap: () => _openShow(show),
              playback: _playButton(episode, show),
            );
          },
        ),
        loadAllDays: true,
      )),
    ]);
  }

  /// Keep the browser open. The mini player (or desktop player) reflects
  /// changes immediately without navigating away from the selected tab.
  Widget _playButton(Episode episode, Show show,
      {bool latest = false, bool filled = false}) {
    final player = widget.playerService;
    return ListenableSelector(
      listenable: player,
      select: () {
        final current = player.currentEpisode?.id == episode.id;
        return (
          current: current,
          busy: current && player.isLoading,
          playing: current && player.isPlaying && !player.hasError,
        );
      },
      builder: (context, state) {
        final (:current, :busy, :playing) = state;
        final label = latest
            ? 'latest from ${show.name}'
            : '${episode.title} ${episode.dateLabel ?? ''}'.trim();
        return IconButton(
          tooltip:
              busy ? 'Loading $label' : '${playing ? 'Pause' : 'Play'} $label',
          onPressed: busy
              ? null
              : () async {
                  if (current &&
                      !player.hasError &&
                      !player.isEpisodeRestored) {
                    await player.togglePlayPause();
                  } else {
                    await player.playEpisode(episode,
                        showEpisodes: show.episodes);
                  }
                  if (!context.mounted ||
                      player.currentEpisode?.id != episode.id ||
                      !player.hasError) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content:
                          Text('Could not play this episode. Try again.')));
                },
          style: filled
              ? InteractionLayer.buttonStyle(const CircleBorder(),
                      onSignal: true)
                  .merge(IconButton.styleFrom(
                      backgroundColor: AppColors.signal,
                      foregroundColor: AppColors.onSignal,
                      minimumSize: const Size.square(36),
                      padding: const EdgeInsets.all(5)))
              : null,
          icon: busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: filled ? AppColors.onSignal : AppColors.signal,
                  size: 28),
        );
      },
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
                'Tap + on any show to see its latest episodes here.',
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
    final selected = shows[_selectedShowId];
    final latestEpisodes = selected?.episodes ??
        (episodes.values.toList()..sort(Episode.newestFirst));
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
                  return _FollowedShows(
                    shows: followedShows,
                    selected: selected,
                    onSelect: (show) => setState(() =>
                        _selectedShowId = show == selected ? null : show.id),
                    onOpen: _openShow,
                  );
                }
                if (index == 1) {
                  return selected == null
                      ? _buildSectionHeader('LATEST FROM YOUR SHOWS')
                      : Container(
                          color: AppColors.surface,
                          padding: const EdgeInsets.only(left: 16, right: 4),
                          child: Row(children: [
                            Expanded(
                                child: Text(selected.name.toUpperCase(),
                                    style: AppTypography.kicker(
                                        color: AppColors.signal),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis)),
                            TextButton.icon(
                              onPressed: () =>
                                  setState(() => _selectedShowId = null),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              label: const Text('All shows'),
                            ),
                          ]),
                        );
                }
                final episode = latestEpisodes[index - 2];
                final show = selected ?? shows[episode.show];
                return _buildEpisodeRow(episode,
                    playback: show == null
                        ? null
                        : _playButton(episode, show, filled: true));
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

  Widget _buildEpisodeRow(Episode episode, {Widget? playback}) {
    return EpisodeListItem(
      key: ValueKey(episode.id),
      episode: episode,
      show: _index.shows[episode.show],
      playerService: widget.playerService,
      storageService: widget.storageService,
      onOpenPlayer: widget.onPlayEpisode,
      showShowName: true,
      followingPlayback: playback,
    );
  }

  Widget _buildShowRow(Show show, {String? dayLabel}) {
    final latest = _index.shows[show.id] ?? show;
    return ShowListItem(
      show: latest,
      playback: latest.episodes.isEmpty
          ? null
          : _playButton(latest.episodes.first, latest, latest: true),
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
      width: (MediaQuery.sizeOf(context).width - 32).clamp(220.0, 330.0),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: AppInkWell(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                PlayerHeroCover(name: episode.show, size: 54),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(episode.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium),
                      Text(progressLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                          value: progress.progressPercentage,
                          minHeight: 3,
                          color: AppColors.signal,
                          backgroundColor: AppColors.outline),
                    ])),
                const SizedBox(width: 12),
                const CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.signal,
                    child: Icon(Icons.play_arrow_rounded,
                        color: AppColors.onSignal)),
              ])),
        ),
      ),
    );
  }
}

class _FollowedShows extends StatelessWidget {
  const _FollowedShows(
      {required this.shows,
      required this.selected,
      required this.onSelect,
      required this.onOpen});

  final List<Show> shows;
  final Show? selected;
  final ValueChanged<Show> onSelect;
  final ValueChanged<Show> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Text('FOLLOWED SHOWS',
              style: AppTypography.kicker(color: AppColors.signal))),
      SizedBox(
        height: 148 + MediaQuery.textScalerOf(context).scale(18),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
            ...ScrollConfiguration.of(context).dragDevices,
            PointerDeviceKind.mouse,
          }),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            itemCount: shows.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final show = shows[index];
              final active = selected == show;
              return Semantics(
                selected: active,
                button: true,
                label: show.name,
                onLongPressHint: 'Open show details',
                child: AppInkWell(
                  key: ValueKey('filter-${show.id}'),
                  onTap: () => onSelect(show),
                  onLongPress: () => onOpen(show),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md)),
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      width: 138,
                      child: Column(children: [
                        Stack(children: [
                          Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      width: 2,
                                      color: active
                                          ? AppColors.signal
                                          : Colors.transparent)),
                              child:
                                  PlayerHeroCover(name: show.name, size: 114)),
                          if (active)
                            const Positioned(
                                right: 11,
                                top: 11,
                                child: CircleAvatar(
                                    radius: 10,
                                    backgroundColor: AppColors.signal,
                                    child: Icon(Icons.check_rounded,
                                        size: 16, color: AppColors.onSignal))),
                        ]),
                        const SizedBox(height: 4),
                        ExcludeSemantics(
                            child: Text(show.name.split(' - ').first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                        fontSize: 13,
                                        color: active
                                            ? AppColors.signal
                                            : AppColors.textPrimary))),
                      ])),
                ),
              );
            },
          ),
        ),
      ),
    ]);
  }
}
