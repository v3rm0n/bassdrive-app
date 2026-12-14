import 'package:flutter/material.dart';

import '../models/archive_day.dart';
import '../models/episode.dart';
import '../models/show.dart';
import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';
import '../widgets/action_strip.dart';
import '../widgets/archive_retry.dart';
import '../widgets/episode_list_item.dart';
import '../widgets/show_artwork_filter.dart';

enum SortOption {
  dateNewest,
  dateOldest,
  nameAZ,
  showAZ,
}

class FavouritesScreen extends StatefulWidget {
  final Map<String, ArchiveDay> archive;
  final ShowIndex? showIndex;
  final bool isArchiveLoading;
  final bool hasMissingDays;
  final VoidCallback? onRequestAllDays;
  final AudioPlayerService playerService;
  final StorageService storageService;
  final VoidCallback? onPlayEpisode;
  final ValueChanged<Show>? onOpenShow;
  const FavouritesScreen({
    super.key,
    required this.archive,
    this.showIndex,
    this.isArchiveLoading = false,
    this.hasMissingDays = false,
    this.onRequestAllDays,
    required this.playerService,
    required this.storageService,
    this.onPlayEpisode,
    this.onOpenShow,
  });

  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen> {
  final TextEditingController _searchController = TextEditingController();
  Map<String, Show> _favouriteShows = {};
  List<Episode> _allFavouriteEpisodes = [];
  List<Episode> _filteredEpisodes = [];
  bool _isLoading = true;
  bool _hasFavourites = false;
  SortOption _currentSort = SortOption.dateNewest;
  String _searchQuery = '';
  String? _selectedShowFilter;

  @override
  void initState() {
    super.initState();
    widget.storageService.favouritesListenable
        .addListener(_onFavouritesChanged);
    _loadFavourites(showSpinner: true);
  }

  @override
  void didUpdateWidget(FavouritesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storageService != widget.storageService) {
      oldWidget.storageService.favouritesListenable
          .removeListener(_onFavouritesChanged);
      widget.storageService.favouritesListenable
          .addListener(_onFavouritesChanged);
      _loadFavourites(showSpinner: false);
    } else if (oldWidget.archive != widget.archive) {
      _loadFavourites(showSpinner: false);
    }
  }

  @override
  void dispose() {
    widget.storageService.favouritesListenable
        .removeListener(_onFavouritesChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onFavouritesChanged() {
    _loadFavourites(requestDays: true);
  }

  Future<void> _loadFavourites(
      {bool showSpinner = false, bool requestDays = false}) async {
    if (showSpinner && mounted) {
      setState(() {
        _isLoading = true;
      });
    }

    final favouriteIds = await widget.storageService.getFavouriteIds();
    if (!mounted) return;
    if (requestDays && favouriteIds.isNotEmpty) widget.onRequestAllDays?.call();
    final index = widget.showIndex ?? ShowIndex(widget.archive);
    final episodes = index.episodes.values
        .where((episode) => favouriteIds.contains(episode.id))
        .toList();

    final shows = <String, Show>{};
    for (final episode in episodes) {
      shows.putIfAbsent(
          episode.show,
          () =>
              index.shows[episode.show] ??
              Show(name: episode.show, episodes: [episode]));
    }

    setState(() {
      _favouriteShows = shows;
      _hasFavourites = favouriteIds.isNotEmpty;
      _allFavouriteEpisodes = episodes;
      if (shows.length < 2 || !shows.containsKey(_selectedShowFilter)) {
        _selectedShowFilter = null;
      }
      _filteredEpisodes = _computeFilteredEpisodes();
      _isLoading = false;
    });
  }

  List<Episode> _computeFilteredEpisodes() {
    var episodes = List<Episode>.from(_allFavouriteEpisodes);

    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      episodes = episodes.where((episode) {
        return episode.name.toLowerCase().contains(query) ||
            episode.show.toLowerCase().contains(query);
      }).toList();
    }

    if (_selectedShowFilter != null && _selectedShowFilter!.isNotEmpty) {
      episodes = episodes
          .where((episode) => episode.show == _selectedShowFilter)
          .toList();
    }

    switch (_currentSort) {
      case SortOption.dateNewest:
        episodes.sort(Episode.newestFirst);
      case SortOption.dateOldest:
        episodes.sort(Episode.oldestFirst);
      case SortOption.nameAZ:
        episodes.sort(Episode.byTitle);
      case SortOption.showAZ:
        episodes.sort((a, b) {
          final showCompare = a.show.compareTo(b.show);
          if (showCompare != 0) return showCompare;
          return Episode.byTitle(a, b);
        });
    }

    return episodes;
  }

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
      _filteredEpisodes = _computeFilteredEpisodes();
    });
  }

  void _onSortChanged(SortOption sort) {
    setState(() {
      _currentSort = sort;
      _filteredEpisodes = _computeFilteredEpisodes();
    });
  }

  void _onShowFilterChanged(String? show) {
    setState(() {
      _selectedShowFilter = show;
      _filteredEpisodes = _computeFilteredEpisodes();
    });
  }

  String _getSortLabel(SortOption sort) {
    switch (sort) {
      case SortOption.dateNewest:
        return 'Newest';
      case SortOption.dateOldest:
        return 'Oldest';
      case SortOption.nameAZ:
        return 'Title A-Z';
      case SortOption.showAZ:
        return 'Show A-Z';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uniqueShows = _favouriteShows.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final canRetry =
        _hasFavourites && widget.hasMissingDays && !widget.isArchiveLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Favourites'),
        actions: [
          if (!_isLoading && _allFavouriteEpisodes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: Center(
                child: Text(
                  '${_filteredEpisodes.length} saved',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: _isLoading ||
              (_allFavouriteEpisodes.isEmpty && widget.isArchiveLoading)
          ? const Center(child: CircularProgressIndicator())
          : _allFavouriteEpisodes.isEmpty
              ? _buildEmptyState(theme, canRetry)
              : Column(
                  children: [
                    if (canRetry)
                      ArchiveRetry(onRetry: widget.onRequestAllDays),
                    if (widget.isArchiveLoading)
                      const LinearProgressIndicator(minHeight: 2),
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      decoration: const BoxDecoration(
                        color: AppColors.background,
                        border: Border(
                          bottom: BorderSide(color: AppColors.outline),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            decoration: InputDecoration(
                              hintText: 'Search favourites...',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        _searchController.clear();
                                        _onSearchChanged('');
                                      },
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                Text(
                                  'SORT',
                                  style: AppTypography.kicker(size: 10),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                for (final sort in SortOption.values)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _FilterPill(
                                      label: _getSortLabel(sort),
                                      isSelected: _currentSort == sort,
                                      onTap: () => _onSortChanged(sort),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _loadFavourites,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            if (uniqueShows.length > 1)
                              SliverToBoxAdapter(
                                child: ShowArtworkFilter(
                                  heading: 'SHOWS IN FAVOURITES',
                                  shows: uniqueShows,
                                  selectedId: _selectedShowFilter,
                                  onChanged: _onShowFilterChanged,
                                  onOpen: widget.onOpenShow,
                                ),
                              ),
                            if (_filteredEpisodes.isEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.search_off_rounded,
                                        size: 40,
                                        color: AppColors.textMuted,
                                      ),
                                      const SizedBox(height: AppSpacing.md),
                                      Text(
                                        'No matches found',
                                        style: theme.textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      StripAction(
                                        onPressed: () {
                                          _searchController.clear();
                                          _onSearchChanged('');
                                          _onShowFilterChanged(null);
                                        },
                                        icon: const Icon(Icons.clear_all),
                                        label: 'Clear all filters',
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              SliverPadding(
                                padding: const EdgeInsets.only(bottom: 16),
                                sliver: SliverList.builder(
                                  itemCount: _filteredEpisodes.length,
                                  itemBuilder: (context, index) {
                                    final episode = _filteredEpisodes[index];
                                    return EpisodeListItem(
                                      key: ValueKey(episode.id),
                                      episode: episode,
                                      show: _favouriteShows[episode.show],
                                      playerService: widget.playerService,
                                      storageService: widget.storageService,
                                      onOpenPlayer: widget.onPlayEpisode,
                                      withArtwork: true,
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, bool canRetry) {
    if (canRetry) {
      return ArchiveRetry(onRetry: widget.onRequestAllDays, empty: true);
    }
    return Center(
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
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(color: AppColors.outlineStrong),
                ),
                child: const Icon(
                  Icons.favorite_border_rounded,
                  size: 28,
                  color: AppColors.signal,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'No favourites yet',
                style: theme.textTheme.displaySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tap the heart on any episode to save it here.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.signal : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: AppInkWell(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm)),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(
              color: isSelected ? AppColors.signal : AppColors.outline,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color:
                      isSelected ? AppColors.onSignal : AppColors.textSecondary,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
