import 'dart:async';

import 'package:audio_service/audio_service.dart'
    show AudioService, AudioServiceConfig;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'models/api_response.dart';
import 'models/episode.dart';
import 'models/listening_progress.dart';
import 'models/show.dart';
import 'models/show_index.dart';
import 'services/api_service.dart';
import 'services/audio_player_service.dart';
import 'services/download_service.dart';
import 'services/storage_service.dart';
import 'services/sync/app_sync_service.dart';
import 'ui/theme/app_theme_tokens.dart';
import 'utils/platform_utils.dart';
import 'utils/theme.dart';
import 'utils/web_safe_area.dart';
import 'widgets/adaptive_navigation.dart';
import 'widgets/full_player.dart';
import 'widgets/mini_player.dart';
import 'screens/archive_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/favourites_screen.dart';
import 'screens/show_detail_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fonts ship with the app so it looks the same without a connection.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    for (final family in ['BigShoulders', 'InstrumentSans']) {
      final license =
          await rootBundle.loadString('assets/google_fonts/$family-OFL.txt');
      yield LicenseEntryWithLineBreaks(<String>['google_fonts'], license);
    }
  });

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
    JustAudioMediaKit.ensureInitialized(
      linux: true,
      windows: false,
      android: false,
      iOS: false,
      macOS: false,
    );
  }

  await StorageService().initialize();
  if (DownloadService.isSupported) {
    await DownloadService().initialize();
  }

  final playerService = AudioPlayerService();
  await AudioService.init(
    builder: () => playerService.mediaHandler,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'io.maido.bassdrive.channel.audio',
      androidNotificationChannelName: 'Bassdrive Radio',
      androidNotificationOngoing: true,
    ),
  );
  AppSyncService.instance.start();
  runApp(BassdriveApp(playerService: playerService));
}

class BassdriveApp extends StatelessWidget {
  const BassdriveApp({super.key, this.playerService});

  final AudioPlayerService? playerService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bassdrive Radio',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      builder: (context, child) => WebSafeAreaMediaQuery(
        child: child ?? const SizedBox.shrink(),
      ),
      home: HomeScreen(playerService: playerService),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.apiService,
    this.playerService,
    this.storageService,
    this.now,
  });

  final ApiService? apiService;
  final AudioPlayerService? playerService;
  final StorageService? storageService;
  final DateTime Function()? now;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final ApiService _apiService;
  late final AudioPlayerService _playerService;
  late final StorageService _storageService;
  late final bool _ownsPlayerService;
  late final DateTime Function() _now;

  int _currentIndex = 0;
  final Set<int> _visitedTabs = {0};
  ApiResponse? _apiResponse;
  final _showIndex = ValueNotifier(ShowIndex(const {}));
  int _openArchiveViews = 0;

  void _publishArchive(ApiResponse response) {
    if (_apiResponse?.archive != response.archive) {
      _showIndex.value = ShowIndex(response.archive);
      _playerService.showIndex = _showIndex.value;
    }
    _apiResponse = response;
  }

  DateTime? _archiveFetchedAt;
  bool _isLoading = true;
  int _archiveRequestId = 0;
  int _archiveGeneration = 0;
  final Set<String> _loadingArchiveDays = {};
  final Set<String> _failedArchiveDays = {};
  final Map<String, Future<void>> _inFlightDayRequests = {};
  Timer? _nowPlayingTimer;
  bool _fetchingNowPlaying = false;

  late bool _lastIsPlaying;
  late bool _lastIsLive;
  String? _lastPlayerEpisodeId;
  late PlayerState _lastPlayerState;
  String? _lastPlayerError;
  String? _lastLiveNowPlaying;

  @override
  void initState() {
    super.initState();
    _apiService = widget.apiService ?? ApiService();
    _playerService = widget.playerService ?? AudioPlayerService();
    _storageService = widget.storageService ?? StorageService();
    _ownsPlayerService = widget.playerService == null;
    _now = widget.now ?? DateTime.now;

    _lastIsPlaying = _playerService.isPlaying;
    _lastIsLive = _playerService.isLive;
    _lastPlayerEpisodeId = _playerService.currentEpisode?.id;
    _lastPlayerState = _playerService.state;
    _lastPlayerError = _playerService.error;
    _lastLiveNowPlaying = _playerService.liveNowPlaying;

    _loadData();
    _playerService.addListener(_onPlayerStateChanged);
    FocusManager.instance.addEarlyKeyEventHandler(_handlePlaybackShortcut);
    unawaited(_restoreLastEpisode());
    _progressTimer =
        Timer.periodic(const Duration(seconds: 5), (_) => _saveProgress());
  }

  Future<void> _restoreLastEpisode() async {
    final player = _playerService;
    if (player.isLive || player.currentEpisode != null) return;

    final episode = await _storageService.getLastPlayedEpisode();
    if (episode == null || !mounted) return;

    final progress = _storageService.getProgressSync(episode.id);
    if (!mounted || player.isLive || player.currentEpisode != null) return;
    if (progress?.isCompleted == true) {
      await _storageService.clearLastPlayedEpisode();
      return;
    }
    player.restoreEpisode(
      episode,
      position: progress?.position ?? Duration.zero,
      duration: progress?.duration ?? Duration.zero,
    );
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handlePlaybackShortcut);
    _showIndex.dispose();
    _progressTimer?.cancel();
    _nowPlayingTimer?.cancel();
    _playerService.removeListener(_onPlayerStateChanged);
    if (_ownsPlayerService) {
      _playerService.dispose();
    }
    super.dispose();
  }

  void _onPlayerStateChanged() {
    if (!mounted) return;
    final player = _playerService;
    if (player.state == PlayerState.paused ||
        (player.isPlaying && player.currentEpisode?.id != _lastEpisodeId)) {
      _saveProgress();
    }

    final isPlaying = player.isPlaying;
    final isLive = player.isLive;
    final episodeId = player.currentEpisode?.id;
    final playerState = player.state;
    final error = player.error;
    final liveNowPlaying = player.liveNowPlaying;

    // Ignore frequent audio position/duration ticks that do not affect shell chrome.
    if (isPlaying == _lastIsPlaying &&
        isLive == _lastIsLive &&
        episodeId == _lastPlayerEpisodeId &&
        playerState == _lastPlayerState &&
        error == _lastPlayerError &&
        liveNowPlaying == _lastLiveNowPlaying) {
      return;
    }

    _lastIsPlaying = isPlaying;
    _lastIsLive = isLive;
    _lastPlayerEpisodeId = episodeId;
    _lastPlayerState = playerState;
    _lastPlayerError = error;
    _lastLiveNowPlaying = liveNowPlaying;
    setState(() {});
  }

  Timer? _progressTimer;
  String? _lastEpisodeId;
  Duration? _lastSavedPosition;

  void _saveProgress() {
    final player = _playerService;
    final episode = player.currentEpisode;
    if (episode == null ||
        player.isLive ||
        !(player.isPlaying || player.state == PlayerState.paused) ||
        player.isEpisodeRestored) {
      return;
    }

    final position = player.position;
    final duration = player.duration;
    if (_lastEpisodeId == episode.id && _lastSavedPosition == position) return;
    _lastEpisodeId = episode.id;
    _lastSavedPosition = position;
    unawaited(_persistProgress(ListeningProgress(
      episodeId: episode.id,
      episodeName: episode.displayName,
      showName: episode.show,
      position: position,
      duration: duration > Duration.zero ? duration : null,
      lastPlayed: DateTime.now(),
    )));
  }

  Future<void> _persistProgress(ListeningProgress progress) async {
    try {
      await _storageService.saveProgress(progress);
      final duration = progress.duration;
      if (duration != null &&
          progress.position >= duration - const Duration(seconds: 30)) {
        await _storageService.markEpisodeCompleted(progress.episodeId);
      }
    } catch (e) {
      debugPrint('Error saving progress: $e');
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = _apiResponse == null);

    final cachedEntry = await _storageService.getCachedArchiveEntry();
    if (!mounted) return;
    if (cachedEntry != null && _apiResponse == null) {
      _archiveFetchedAt = cachedEntry.fetchedAt;
      _playerService.setLiveStreamUrl(cachedEntry.response.live);
      setState(() {
        _publishArchive(cachedEntry.response);
        _isLoading = false;
      });
      _startNowPlayingPolling();
      if (cachedEntry.isFresh(now: _now())) {
        final url = cachedEntry.response.scheduleUrl;
        if (url != null && cachedEntry.response.schedule.isEmpty) {
          unawaited(_loadSchedule(url, _archiveRequestId));
        }
        return;
      }
    }

    await _fetchArchive();
  }

  Future<void> _refreshArchive({
    String? activeDay,
    bool loadAllDays = false,
  }) async {
    final refreshed = await _fetchArchive(
      showRefreshError: true,
    );
    if (!refreshed || !mounted) return;
    if (loadAllDays) {
      await _ensureAllArchiveDaysLoaded();
    } else if (activeDay != null) {
      await _ensureArchiveDayLoaded(activeDay);
    }
  }

  void _startNowPlayingPolling() {
    unawaited(_refreshNowPlaying());
    _nowPlayingTimer ??= Timer.periodic(
      const Duration(minutes: 2),
      (_) => unawaited(_refreshNowPlaying()),
    );
  }

  void _persistArchiveCache(ApiResponse response, {DateTime? fetchedAt}) {
    unawaited(
      _storageService
          .saveCachedArchive(response, fetchedAt: fetchedAt)
          .catchError((Object error) {
        debugPrint('Error saving archive cache: $error');
      }),
    );
  }

  Future<bool> _fetchArchive({
    bool showRefreshError = false,
  }) async {
    // A slow startup fetch must not overwrite a successful pull-to-refresh.
    final requestId = ++_archiveRequestId;
    final ApiResponse fetched;
    try {
      fetched = await _apiService.fetchArchive();
    } catch (_) {
      if (!mounted || requestId != _archiveRequestId) return false;
      if (_apiResponse == null) {
        setState(() => _isLoading = false);
      } else if (showRefreshError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not refresh archive. Showing saved copy.'),
          ),
        );
      }
      return false;
    }

    if (!mounted || requestId != _archiveRequestId) return false;

    // Merge against the latest state, including days that finished in flight.
    final previous = _apiResponse;
    final sameVersion = previous != null &&
        fetched.archive.isEmpty &&
        fetched.updated != null &&
        fetched.updated == previous.updated &&
        mapEquals(fetched.archiveDayUrls, previous.archiveDayUrls);
    var nextResponse =
        sameVersion ? fetched.withArchiveDays(previous.archive) : fetched;
    if (previous != null && fetched.scheduleUrl != null &&
        fetched.schedule.isEmpty && previous.schedule.isNotEmpty) {
      nextResponse = nextResponse.withSchedule(previous.schedule);
    }
    final fetchedAt = _now().toUtc();
    _archiveFetchedAt = fetchedAt;

    if (!sameVersion) {
      _archiveGeneration++;
      _loadingArchiveDays.clear();
      _failedArchiveDays.clear();
      _inFlightDayRequests.clear();
    }

    _playerService.setLiveStreamUrl(nextResponse.live);
    setState(() {
      _publishArchive(nextResponse);
      _isLoading = false;
    });
    _persistArchiveCache(nextResponse, fetchedAt: fetchedAt);
    _startNowPlayingPolling();
    final scheduleUrl = fetched.scheduleUrl;
    if (scheduleUrl != null) {
      unawaited(_loadSchedule(scheduleUrl, requestId));
    }
    if (!sameVersion && _openArchiveViews > 0) {
      unawaited(_ensureAllArchiveDaysLoaded());
    }
    if (_currentIndex == 2) {
      unawaited(_maybeLoadFavouritesArchive());
    }
    return true;
  }

  Future<void> _loadSchedule(String url, int requestId) async {
    try {
      final slots = await _apiService.fetchSchedule(url);
      if (!mounted || requestId != _archiveRequestId) return;
      final updated = _apiResponse!.withSchedule(slots);
      setState(() => _apiResponse = updated);
      _persistArchiveCache(updated, fetchedAt: _archiveFetchedAt);
    } catch (error) {
      debugPrint('Keeping saved schedule after fetch failed: $error');
    }
  }

  Future<void> _ensureArchiveDayLoaded(String day) {
    final data = _apiResponse;
    if (data == null || data.isDayLoaded(day)) return Future.value();
    final url = data.archiveDayUrls[day];
    if (url == null) return Future.value();

    final existing = _inFlightDayRequests[day];
    if (existing != null) return existing;

    late final Future<void> future;
    future = _fetchArchiveDay(day, url, _archiveGeneration).whenComplete(() {
      if (identical(_inFlightDayRequests[day], future)) {
        _inFlightDayRequests.remove(day);
      }
    });
    _inFlightDayRequests[day] = future;
    return future;
  }

  Future<void> _fetchArchiveDay(String day, String url, int generation) async {
    setState(() {
      _failedArchiveDays.remove(day);
      _loadingArchiveDays.add(day);
    });

    try {
      final archiveDay = await _apiService.fetchArchiveDay(day, url);
      if (!mounted || generation != _archiveGeneration) return;
      final current = _apiResponse;
      if (current == null) return;
      final updated = current.withArchiveDays({day: archiveDay});
      setState(() {
        _publishArchive(updated);
        _loadingArchiveDays.remove(day);
        _failedArchiveDays.remove(day);
      });
      _persistArchiveCache(updated, fetchedAt: _archiveFetchedAt);
    } catch (_) {
      if (!mounted || generation != _archiveGeneration) return;
      setState(() {
        _loadingArchiveDays.remove(day);
        _failedArchiveDays.add(day);
      });
    }
  }

  Future<void> _ensureAllArchiveDaysLoaded() async {
    final data = _apiResponse;
    if (data == null || data.hasAllArchiveDays) return;
    await Future.wait([
      for (final day in data.unloadedDays) _ensureArchiveDayLoaded(day),
    ]);
  }

  Future<void> _maybeLoadFavouritesArchive() async {
    final data = _apiResponse;
    if (data == null || data.hasAllArchiveDays) return;
    final favourites = await _storageService.getFavouriteIds();
    if (!mounted || favourites.isEmpty) return;
    await _ensureAllArchiveDaysLoaded();
  }

  Future<void> _refreshNowPlaying() async {
    if (_fetchingNowPlaying) return;
    _fetchingNowPlaying = true;
    try {
      final title = await _apiService.fetchNowPlaying();
      if (mounted) _playerService.updateLiveMetadata(title);
    } finally {
      _fetchingNowPlaying = false;
    }
  }

  void _selectTab(int index) {
    if (_currentIndex == index) return;
    setState(() {
      _visitedTabs.add(index);
      _currentIndex = index;
    });
    if (index == 2) {
      unawaited(_maybeLoadFavouritesArchive());
    }
  }

  void _navigateToPlayer() {
    _selectTab(0);
  }

  KeyEventResult _handlePlaybackShortcut(KeyEvent event) {
    if ((!PlatformUtils.isDesktop && !PlatformUtils.isWeb) ||
        (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
      return KeyEventResult.ignored;
    }

    final keyboard = HardwareKeyboard.instance;
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        focusContext?.widget is EditableText ||
        focusContext?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }

    final player = _playerService;
    final liveUrl = _apiResponse?.live;
    final canSkip = player.currentEpisode != null &&
        !player.isLive &&
        (player.isPlaying || player.state == PlayerState.paused);

    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
        if (event is KeyRepeatEvent) return KeyEventResult.handled;
        if (player.isLive || player.currentEpisode != null) {
          unawaited(player.togglePlayPause());
        } else if (liveUrl != null) {
          unawaited(player.playLiveStream(liveUrl));
        } else {
          return KeyEventResult.ignored;
        }
      case LogicalKeyboardKey.arrowLeft when canSkip:
        unawaited(player.skipBackward(const Duration(seconds: 10)));
      case LogicalKeyboardKey.arrowRight when canSkip:
        unawaited(player.skipForward(const Duration(seconds: 30)));
      case LogicalKeyboardKey.arrowUp:
        unawaited(player.adjustVolume(0.1));
      case LogicalKeyboardKey.arrowDown:
        unawaited(player.adjustVolume(-0.1));
      case LogicalKeyboardKey.keyM:
        if (event is KeyDownEvent) unawaited(player.toggleMute());
      case LogicalKeyboardKey.keyL when liveUrl != null:
        if (event is KeyDownEvent) unawaited(player.playLiveStream(liveUrl));
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _openEpisodeShow(Episode episode) {
    _openShow(Show(name: episode.show, episodes: [episode]));
  }

  void _beginArchiveView() {
    _openArchiveViews++;
    unawaited(_ensureAllArchiveDaysLoaded());
  }

  void _endArchiveView() => _openArchiveViews--;

  Future<void> _openShow(Show show) async {
    _beginArchiveView();
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => ValueListenableBuilder<ShowIndex>(
            valueListenable: _showIndex,
            builder: (context, index, _) => ShowDetailScreen(
              show: index.resolve(show),
              playerService: _playerService,
              storageService: _storageService,
              onPlayEpisode: _navigateToPlayer,
            ),
          ),
        ),
      );
    } finally {
      _endArchiveView();
    }
  }

  Widget _buildTabSlot({
    required int tabIndex,
    required Widget Function() builder,
  }) {
    if (!_visitedTabs.contains(tabIndex)) {
      return const SizedBox.shrink();
    }
    return TickerMode(
      enabled: _currentIndex == tabIndex,
      child: builder(),
    );
  }

  Widget _archiveStatus(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return _StatusScaffold(
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Tuning in', style: theme.textTheme.displaySmall),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Loading the live stream and show archive.',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      );
    }

    return _StatusScaffold(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: AppColors.error.withValues(alpha: 0.4),
            ),
          ),
          child: const Icon(
            Icons.wifi_off_rounded,
            size: 24,
            color: AppColors.error,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text("Can't reach Bassdrive", style: theme.textTheme.displaySmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Check your connection and try again. Downloaded episodes still play offline.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.lg),
        ElevatedButton.icon(
          onPressed: _loadData,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _apiResponse;
    final hasActiveAudio =
        _playerService.isLive || _playerService.currentEpisode != null;
    final showMiniPlayer = hasActiveAudio && _currentIndex != 0;
    final downloadsSupported = DownloadService.isSupported;

    final content = IndexedStack(
      index: _currentIndex,
      children: [
        _buildTabSlot(
          tabIndex: 0,
          builder: () => data == null && !hasActiveAudio
              ? _archiveStatus(context)
              : FullPlayer(
                  playerService: _playerService,
                  liveStreamUrl: data?.live,
                  schedule: data?.schedule ?? const [],
                  showIndex: _showIndex,
                  onScheduleOpened: _beginArchiveView,
                  onScheduleClosed: _endArchiveView,
                  storageService: _storageService,
                  onOpenShow: _openEpisodeShow,
                  onOpenArchiveShow: _openShow,
                ),
        ),
        _buildTabSlot(
          tabIndex: 1,
          builder: () => data == null
              ? _archiveStatus(context)
              : ArchiveScreen(
                  archive: data.archive,
                  showIndex: _showIndex.value,
                  onOpenShow: _openShow,
                  availableDays: data.days,
                  generation: _archiveGeneration,
                  loadingDays: Set.unmodifiable(_loadingArchiveDays),
                  failedDays: Set.unmodifiable(_failedArchiveDays),
                  playerService: _playerService,
                  storageService: _storageService,
                  onPlayEpisode: _navigateToPlayer,
                  onRequestDay: _ensureArchiveDayLoaded,
                  onRequestAllDays: _ensureAllArchiveDaysLoaded,
                  onRefresh: _refreshArchive,
                ),
        ),
        _buildTabSlot(
          tabIndex: 2,
          builder: () => data == null
              ? _archiveStatus(context)
              : FavouritesScreen(
                  archive: data.archive,
                  showIndex: _showIndex.value,
                  isArchiveLoading:
                      !data.hasAllArchiveDays && _loadingArchiveDays.isNotEmpty,
                  playerService: _playerService,
                  storageService: _storageService,
                  onPlayEpisode: _navigateToPlayer,
                ),
        ),
        if (downloadsSupported)
          _buildTabSlot(
            tabIndex: 3,
            builder: () => DownloadsScreen(
              playerService: _playerService,
              storageService: _storageService,
              onPlayEpisode: _navigateToPlayer,
            ),
          ),
      ],
    );

    final destinations = [
      const NavigationItem(
        icon: Icons.radio_outlined,
        selectedIcon: Icons.radio,
        label: 'Radio',
        index: 0,
        isProminent: true,
      ),
      const NavigationItem(
        icon: Icons.library_music_outlined,
        selectedIcon: Icons.library_music,
        label: 'Archive',
        index: 1,
      ),
      const NavigationItem(
        icon: Icons.favorite_outline,
        selectedIcon: Icons.favorite,
        label: 'Favourites',
        index: 2,
      ),
      if (downloadsSupported)
        const NavigationItem(
          icon: Icons.download_outlined,
          selectedIcon: Icons.download,
          label: 'Downloads',
          index: 3,
        ),
    ];

    return AdaptiveNavigation(
      currentIndex: _currentIndex,
      onDestinationSelected: _selectTab,
      destinations: destinations,
      content: content,
      isAudioPlaying: _playerService.isPlaying,
      isLiveAudio: _playerService.isLive,
      bottomDock: showMiniPlayer
          ? MiniPlayer(
              playerService: _playerService,
              onTap: _navigateToPlayer,
            )
          : null,
    );
  }
}

class _StatusScaffold extends StatelessWidget {
  const _StatusScaffold({
    required this.children,
  });

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  border: Border.all(color: AppColors.outlineStrong),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
