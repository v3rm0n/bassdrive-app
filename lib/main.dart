import 'dart:async';

import 'package:audio_service/audio_service.dart'
    show AudioService, AudioServiceConfig;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import 'models/api_response.dart';
import 'models/archive_day.dart';
import 'models/episode.dart';
import 'models/listening_progress.dart';
import 'models/show.dart';
import 'models/show_index.dart';
import 'screens/archive_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/favourites_screen.dart';
import 'screens/show_detail_screen.dart';
import 'services/api_service.dart';
import 'services/archive_controller.dart';
import 'services/audio_player_service.dart';
import 'services/car_library.dart';
import 'services/download_service.dart';
import 'services/storage_service.dart';
import 'services/sync/app_sync_service.dart';
import 'ui/player/show_art.dart';
import 'ui/theme/app_theme_tokens.dart';
import 'utils/platform_utils.dart';
import 'utils/theme.dart';
import 'utils/app_safe_area.dart';
import 'widgets/action_strip.dart';
import 'widgets/adaptive_navigation.dart';
import 'widgets/full_player.dart';
import 'widgets/mini_player.dart';
import 'widgets/settings_sheet.dart';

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
  final archive =
      ArchiveController(api: ApiService(), storage: StorageService());
  final startup = archive.load();
  playerService.carLibrary.prepare = (allDays) async {
    if (archive.data == null) await startup;
    if (archive.data == null) await archive.load();
    if (allDays) await archive.ensureAllDaysLoaded();
    final data = archive.data;
    if (data != null) {
      playerService.setLiveStreamUrl(data.live);
      playerService.showIndex = ShowIndex(data.archive);
    }
  };
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    connectCarPlay(playerService.mediaHandler);
  }
  await AudioService.init(
    builder: () => playerService.mediaHandler,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'io.maido.bassdrive.channel.audio',
      androidNotificationChannelName: 'Bassdrive Radio',
      androidNotificationOngoing: true,
    ),
  );
  AppSyncService.instance.start();
  runApp(BassdriveApp(playerService: playerService, archive: archive));
}

class BassdriveApp extends StatelessWidget {
  const BassdriveApp({super.key, this.playerService, this.archive});
  final ArchiveController? archive;

  final AudioPlayerService? playerService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bassdrive Radio',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      builder: (context, child) => AppSafeAreaMediaQuery(
        child: child ?? const SizedBox.shrink(),
      ),
      home: HomeScreen(playerService: playerService, archive: archive),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.archive,
    this.apiService,
    this.playerService,
    this.storageService,
    this.now,
  });

  final ArchiveController? archive;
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
  late final ArchiveController _archive;
  ApiResponse? get _apiResponse => _archive.data;

  int _currentIndex = 0;
  final Set<int> _visitedTabs = {0};
  final _showIndex = ValueNotifier(ShowIndex(const {}));
  Map<String, ArchiveDay>? _indexedArchive;
  bool _artworkCachePending = false;
  int _openArchiveViews = 0;
  Timer? _nowPlayingTimer;
  Object? _nowPlayingRequest;

  late bool _lastIsPlaying;
  late bool _lastIsLive;
  String? _lastPlayerEpisodeId;
  late PlayerState _lastPlayerState;
  String? _lastPlayerError;
  String? _lastLiveNowPlaying;

  @override
  void initState() {
    super.initState();
    _apiService = widget.apiService ?? widget.archive?.api ?? ApiService();
    _playerService = widget.playerService ?? AudioPlayerService();
    _storageService = widget.storageService ?? StorageService();
    _ownsPlayerService = widget.playerService == null;
    _archive = (widget.archive ??
        ArchiveController(
          api: _apiService,
          storage: _storageService,
          now: widget.now ?? DateTime.now,
        ))
      ..addListener(_onArchiveChanged);

    _lastIsPlaying = _playerService.isPlaying;
    _lastIsLive = _playerService.isLive;
    _lastPlayerEpisodeId = _playerService.currentEpisode?.id;
    _lastPlayerState = _playerService.state;
    _lastPlayerError = _playerService.error;
    _lastLiveNowPlaying = _playerService.liveNowPlaying;

    if (widget.archive == null) {
      unawaited(_archive.load());
    } else {
      _onArchiveChanged();
    }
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
    _archive.dispose();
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

    if ((_lastIsPlaying && player.state == PlayerState.paused) ||
        (_lastPlayerEpisodeId != null &&
            _lastPlayerEpisodeId != player.currentEpisode?.id)) {
      unawaited(_storageService
          .finishProgressWrites()
          .then((_) => AppSyncService.instance.flushProgress()));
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

  String? _registeredLiveUrl;
  bool _wasRefreshing = false;

  void _onArchiveChanged() {
    final finished = _wasRefreshing && !_archive.isRefreshing;
    _wasRefreshing = _archive.isRefreshing;
    final data = _archive.data;
    if (data != null && data.archive != _indexedArchive) {
      _indexedArchive = data.archive;
      _showIndex.value = ShowIndex(data.archive);
      _playerService.showIndex = _showIndex.value;
      _artworkCachePending = data.archive.isNotEmpty;
    }
    // Batch concurrent day loads, including when the last request failed.
    if (_artworkCachePending && data != null && _archive.loadingDays.isEmpty) {
      _artworkCachePending = false;
      unawaited(_cacheOfflineArtwork(data.hasAllArchiveDays));
    }
    final live = data?.live;
    if (live != null && live != _registeredLiveUrl) {
      _registeredLiveUrl = live;
      _playerService.setLiveStreamUrl(live);
      _startNowPlayingPolling();
    } else if (finished && !_archive.refreshFailed && live != null) {
      unawaited(_refreshNowPlaying());
    }
    if (finished && _openArchiveViews > 0) {
      unawaited(_archive.ensureAllDaysLoaded());
    } else if (finished && _currentIndex == 2) {
      unawaited(_maybeLoadFavouritesArchive());
    }
    setState(() {});
  }

  Future<void> _cacheOfflineArtwork(bool complete) async {
    final shows = _showIndex.value.shows.values;
    try {
      await _storageService.cacheArtworkAlternates(
          shows.expand(ShowArt.alternateIds).toSet(),
          complete: complete);
    } catch (error) {
      debugPrint('Could not cache offline artwork: $error');
    }
  }

  Future<void> _refreshArchive({
    String? activeDay,
    bool loadAllDays = false,
  }) async {
    await _archive.refresh(activeDay: activeDay, loadAllDays: loadAllDays);
    if (!mounted) return;
    if (_archive.refreshFailed && _archive.data != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not refresh archive. Showing saved copy.'),
        ),
      );
    }
  }

  void _startNowPlayingPolling() {
    // A cached stream's poll may still be in flight when the live URL changes.
    _nowPlayingRequest = null;
    unawaited(_refreshNowPlaying());
    _nowPlayingTimer ??= Timer.periodic(
      const Duration(minutes: 2),
      (_) => unawaited(_refreshNowPlaying()),
    );
  }

  Future<void> _maybeLoadFavouritesArchive() async {
    final data = _apiResponse;
    if (data == null || data.hasAllArchiveDays) return;
    final favourites = await _storageService.getFavouriteIds();
    if (!mounted || favourites.isEmpty) return;
    await _archive.ensureAllDaysLoaded();
  }

  Future<void> _refreshNowPlaying() async {
    if (_nowPlayingRequest != null) return;
    final request = _nowPlayingRequest = Object();
    try {
      final title = await _apiService.fetchNowPlaying();
      if (mounted && _nowPlayingRequest == request) {
        _playerService.updateLiveMetadata(title);
      }
    } finally {
      if (_nowPlayingRequest == request) _nowPlayingRequest = null;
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
        unawaited(player.skipForward(const Duration(seconds: 10)));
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
    unawaited(_archive.ensureAllDaysLoaded());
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

    if (_archive.isLoading) {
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
        StripAction(
          onPressed: _archive.load,
          icon: const Icon(Icons.refresh),
          label: 'Try again',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _apiResponse;
    final hasActiveAudio =
        _playerService.isLive || _playerService.currentEpisode != null;
    final showsSidebar = AdaptiveNavigation.showsSidebar(context);
    final split = _currentIndex != 0 &&
        (data != null || hasActiveAudio) &&
        showsSidebar &&
        MediaQuery.sizeOf(context).width >= 1100;
    final showMiniPlayer = !split && hasActiveAudio && _currentIndex != 0;
    final downloadsSupported = DownloadService.isSupported;

    final player = FullPlayer(
      showWordmark: !showsSidebar,
      playerService: _playerService,
      liveStreamUrl: data?.live,
      schedule: data?.schedule ?? const [],
      showIndex: _showIndex,
      onScheduleOpened: _beginArchiveView,
      onScheduleClosed: _endArchiveView,
      storageService: _storageService,
      onOpenShow: _openEpisodeShow,
      onOpenArchiveShow: _openShow,
    );
    final content = IndexedStack(
      index: _currentIndex,
      children: [
        _buildTabSlot(
          tabIndex: 0,
          builder: () => split
              ? const SizedBox.shrink()
              : data == null && !hasActiveAudio
                  ? _archiveStatus(context)
                  : player,
        ),
        _buildTabSlot(
          tabIndex: 1,
          builder: () => data == null
              ? _archiveStatus(context)
              : ArchiveScreen(
                  now: widget.now ?? DateTime.now,
                  archive: data.archive,
                  showIndex: _showIndex.value,
                  onOpenShow: _openShow,
                  availableDays: data.days,
                  generation: _archive.generation,
                  loadingDays: _archive.loadingDays,
                  failedDays: _archive.failedDays,
                  playerService: _playerService,
                  storageService: _storageService,
                  onPlayEpisode: _navigateToPlayer,
                  onRequestDay: _archive.ensureDayLoaded,
                  onRequestAllDays:
                      _currentIndex == 1 ? _archive.ensureAllDaysLoaded : null,
                  onRefresh: _refreshArchive,
                ),
        ),
        _buildTabSlot(
          tabIndex: 2,
          builder: () => data == null
              ? _archiveStatus(context)
              : FavouritesScreen(
                  onOpenShow: _openShow,
                  archive: data.archive,
                  showIndex: _showIndex.value,
                  onRequestAllDays:
                      _currentIndex == 2 ? _archive.ensureAllDaysLoaded : null,
                  hasMissingDays:
                      data.unloadedDays.any(_archive.failedDays.contains),
                  isArchiveLoading: !data.hasAllArchiveDays &&
                      _archive.loadingDays.isNotEmpty,
                  playerService: _playerService,
                  storageService: _storageService,
                  onPlayEpisode: _navigateToPlayer,
                ),
        ),
        if (downloadsSupported)
          _buildTabSlot(
            tabIndex: 3,
            builder: () => DownloadsScreen(
              showIndex: _showIndex.value,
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
      sidePlayer: split ? player : null,
      sidebarActions: [
        SidebarAction(
          icon: Icons.bookmarks_outlined,
          label: 'Moments',
          onTap: () => player.openMoments(context),
        ),
        if (player.schedule.isNotEmpty)
          SidebarAction(
            icon: Icons.calendar_month_outlined,
            label: 'Schedule',
            onTap: () => player.openBroadcastSchedule(context),
          ),
        const Divider(height: 24),
        SidebarAction(
          icon: Icons.settings_outlined,
          label: 'Settings',
          onTap: () =>
              showSettingsSheet(context, storageService: _storageService),
        ),
      ],
      isAudioPlaying: _playerService.isPlaying,
      isLiveAudio: _playerService.isLive,
      bottomDock: showMiniPlayer
          ? MiniPlayer(
              showIndex: _showIndex.value,
              storageService: _storageService,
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
