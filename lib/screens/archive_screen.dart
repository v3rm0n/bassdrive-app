import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/archive_day.dart';
import '../models/show.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../widgets/show_list_item.dart';
import 'show_detail_screen.dart';

class ArchiveScreen extends StatefulWidget {
  final Map<String, ArchiveDay> archive;
  final AudioPlayerService playerService;
  final StorageService storageService;
  final VoidCallback? onPlayEpisode;
  final Future<void> Function()? onRefresh;
  const ArchiveScreen({
    super.key,
    required this.archive,
    required this.playerService,
    required this.storageService,
    this.onPlayEpisode,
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
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _tabController = _createTabController(widget.archive.keys.toList());
  }

  @override
  void didUpdateWidget(ArchiveScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldDays = oldWidget.archive.keys.toList();
    final days = widget.archive.keys.toList();
    if (listEquals(oldDays, days)) return;

    final selectedDay = oldDays.isEmpty ? null : oldDays[_tabController.index];
    _tabController.dispose();
    _tabController = _createTabController(days, selectedDay: selectedDay);
  }

  TabController _createTabController(List<String> days, {String? selectedDay}) {
    final today = _weekdays[DateTime.now().weekday - 1];
    final selectedIndex = selectedDay == null ? -1 : days.indexOf(selectedDay);
    final initialIndex =
        selectedIndex < 0 ? days.indexOf(today) : selectedIndex;
    return TabController(
      length: days.length,
      vsync: this,
      initialIndex: initialIndex < 0 ? 0 : initialIndex,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  int get _totalShowsCount {
    var total = 0;
    for (final entry in widget.archive.values) {
      total += entry.shows.length;
    }
    return total;
  }

  List<MapEntry<String, Show>> _getAllFilteredShows() {
    if (_searchQuery.isEmpty) return [];

    final List<MapEntry<String, Show>> results = [];
    for (final entry in widget.archive.entries) {
      final day = entry.key;
      final shows = entry.value.shows;
      for (final show in shows) {
        if (show.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
          results.add(MapEntry(day, show));
        }
      }
    }
    return results;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = widget.archive.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Archive'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: AppColors.outline),
              ),
              child: Text(
                '$_totalShowsCount SHOWS / 7 DAYS',
                style: AppTypography.kicker(
                  size: 10,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
        bottom: _isSearching || days.isEmpty
            ? null
            : TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: days
                    .map((day) => Tab(
                          text: day.substring(0, 3),
                          height: 44,
                        ))
                    .toList(),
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
                hintText: 'Search all shows',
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
              },
            ),
          ),
          Expanded(
            child: _isSearching
                ? _buildSearchResults(_getAllFilteredShows(), theme)
                : _buildSchedule(days, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildSchedule(List<String> days, ThemeData theme) {
    if (days.isEmpty) return _buildEmptyArchive('No shows available', theme);

    return TabBarView(
      key: ObjectKey(_tabController),
      controller: _tabController,
      children: [for (final day in days) _buildDay(day, theme)],
    );
  }

  Widget _buildDay(String day, ThemeData theme) {
    final shows = widget.archive[day]!.shows;
    if (shows.isEmpty) return _buildEmptyArchive('No shows on $day', theme);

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
                '${day.toUpperCase()} SCHEDULE',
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
          child: _withRefresh(ListView.builder(
            physics: widget.onRefresh == null
                ? null
                : const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: shows.length,
            itemBuilder: (context, index) {
              final show = shows[index];
              return ShowListItem(
                show: show,
                onTap: () {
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
                },
              );
            },
          )),
        ),
      ],
    );
  }

  Widget _withRefresh(Widget child) {
    final onRefresh = widget.onRefresh;
    if (onRefresh == null) return child;
    return RefreshIndicator(onRefresh: onRefresh, child: child);
  }

  Widget _buildEmptyArchive(String message, ThemeData theme) {
    final content = Center(
      child: Text(message, style: theme.textTheme.bodyLarge),
    );
    if (widget.onRefresh == null) return content;

    return _withRefresh(
      CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverFillRemaining(hasScrollBody: false, child: content),
        ],
      ),
    );
  }

  Widget _buildSearchResults(
    List<MapEntry<String, Show>> results,
    ThemeData theme,
  ) {
    if (results.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'No shows match "$_searchQuery"',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Search by show or DJ name.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: results.length,
      itemBuilder: (context, index) {
        final entry = results[index];
        final day = entry.key;
        final show = entry.value;
        return ShowListItem(
          show: show,
          dayLabel: day,
          onTap: () {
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
          },
        );
      },
    );
  }
}
