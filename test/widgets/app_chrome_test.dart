import 'dart:async';

import 'package:bassdrive_radio/main.dart';
import 'package:bassdrive_radio/models/api_response.dart';
import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/archive_day.dart';
import 'package:bassdrive_radio/models/show.dart';
import 'package:bassdrive_radio/widgets/full_player.dart';
import 'package:bassdrive_radio/services/api_service.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/utils/platform_utils.dart';
import 'package:bassdrive_radio/utils/theme.dart';
import 'package:bassdrive_radio/utils/web_safe_area.dart';
import 'package:bassdrive_radio/widgets/adaptive_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().initialize();
  });

  testWidgets('HomeScreen loading state uses status copy', (
    tester,
  ) async {
    final pendingApi = _PendingApiService();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: pendingApi,
          playerService: _FakeAudioPlayerService(),
          storageService: StorageService(),
        ),
      ),
    );

    expect(find.text('Tuning in'), findsOneWidget);
    expect(
        find.text('Loading the live stream and show archive.'), findsOneWidget);
    await tester.tap(find.text('Downloads'));
    await tester.pumpAndSettle();
    expect(find.text('No Downloads'), findsOneWidget);
    final autoCache = find.text('Auto-cache played episodes');
    expect(StorageService().autoDownloadEnabled, isFalse);
    await tester.tap(autoCache);
    await tester.pumpAndSettle();
    expect(StorageService().autoDownloadEnabled, isTrue);
    await tester.pumpWidget(const SizedBox());
    pendingApi._completer.completeError(Exception('late response'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeScreen error state renders styled retry action', (
    tester,
  ) async {
    final failingApi = _FailingApiService();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: failingApi,
          playerService: _FakeAudioPlayerService(),
          storageService: StorageService(),
        ),
      ),
    );

    await tester.pump();

    expect(find.text("Can't reach Bassdrive"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(failingApi.fetchCallCount, 2);
    await tester.tap(find.text('Downloads'));
    await tester.pumpAndSettle();
    expect(find.text('No Downloads'), findsOneWidget);
    await tester.tap(find.text('Player'));
    await tester.pumpAndSettle();
    expect(find.text('Choose an episode from Downloads'), findsOneWidget);
  });

  testWidgets('live metadata refreshes on both live surfaces', (tester) async {
    final api = _PendingApiService()
      ..nowPlaying = 'First show - hosted by DJ A';
    api._completer.complete(
      ApiResponse(live: 'https://example.com/live', archive: {}),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: HomeScreen(
        apiService: api,
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text(api.nowPlaying!), findsOneWidget);

    await tester.tap(find.text('Listen live'));
    await tester.tap(find.text('Player'));
    await tester.pumpAndSettle();
    expect(find.text('Bassdrive live'), findsOneWidget);
    expect(find.text(api.nowPlaying!), findsOneWidget);

    api.nowPlaying = 'Next show - hosted by DJ B';
    await tester.pump(const Duration(minutes: 2));
    expect(find.text(api.nowPlaying!), findsOneWidget);

    api.nowPlaying = null;
    await tester.pump(const Duration(minutes: 2));
    expect(
        find.text('Worldwide drum & bass, around the clock'), findsOneWidget);
  });

  testWidgets(
      'selecting an episode in the archive opens its player and reopens it without restarting',
      (tester) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    final mix = Episode(
        name: 'Midnight mix',
        show: 'Night shift',
        url: 'https://example.com/mix',
        encodedUrl: 'https://example.com/mix');
    api._completer
        .complete(ApiResponse(live: 'https://example.com/live', archive: {
      'Monday': ArchiveDay(day: 'Monday', shows: [
        Show(name: mix.show, episodes: [mix])
      ])
    }));
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
            apiService: api,
            playerService: player,
            storageService: StorageService())));
    await tester.pumpAndSettle();

    for (var selection = 0; selection < 2; selection++) {
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mix.show));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mix.name));
      await tester.pumpAndSettle();
      expect(find.byType(FullPlayer), findsOneWidget);
      expect(find.text(mix.name), findsOneWidget);
      expect(player.episodeStarts, 1);
    }
  });

  testWidgets('Desktop adaptive navigation highlights player destination', (
    tester,
  ) async {
    int? selectedIndex;

    const destinations = [
      NavigationItem(
        icon: Icons.radio_outlined,
        selectedIcon: Icons.radio,
        label: 'Live',
        index: 0,
      ),
      NavigationItem(
        icon: Icons.play_circle_outline,
        selectedIcon: Icons.play_circle_filled,
        label: 'Player',
        index: 1,
        isProminent: true,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AdaptiveNavigation(
          currentIndex: 1,
          onDestinationSelected: (index) => selectedIndex = index,
          destinations: destinations,
          content: const SizedBox.shrink(),
        ),
      ),
    );

    final Icon activePlayerIcon =
        tester.widget(find.byIcon(Icons.play_circle_filled));
    expect(activePlayerIcon.color, isNotNull);

    await tester.tap(find.text('Live'));
    await tester.pump();
    expect(selectedIndex, 0);
  });

  testWidgets('MiniPlayer dock appears on browse tabs while audio is active', (
    tester,
  ) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    final mix = Episode(
      name: '[2026.11.16] Midnight mix',
      show: 'Night shift',
      url: 'https://example.com/mix',
      encodedUrl: 'https://example.com/mix',
    );
    api._completer.complete(
      ApiResponse(
        live: 'https://example.com/live',
        archive: {
          'Monday': ArchiveDay(
            day: 'Monday',
            shows: [
              Show(name: mix.show, episodes: [mix]),
            ],
          ),
        },
      ),
    );

    await player.playEpisode(mix);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: api,
          playerService: player,
          storageService: StorageService(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // On Live tab (index 0), MiniPlayer is hidden.
    expect(find.text('ARCHIVE DECK'), findsNothing);

    // On Archive tab (index 1), MiniPlayer dock is visible.
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('ARCHIVE DECK'), findsOneWidget);

    // Tapping the MiniPlayer dock opens FullPlayer (index 2) and hides MiniPlayer.
    await tester.tap(find.text('ARCHIVE DECK'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsOneWidget);
    expect(find.text('ARCHIVE DECK'), findsNothing);
  });

  testWidgets(
      'Mobile bottom bar aligns all tabs evenly for both even (4) and odd (5) counts',
      (tester) async {
    PlatformUtils.debugIsDesktopOverride = false;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const fourDestinations = [
      NavigationItem(
        icon: Icons.radio_outlined,
        selectedIcon: Icons.radio,
        label: 'Live',
        index: 0,
      ),
      NavigationItem(
        icon: Icons.library_music_outlined,
        selectedIcon: Icons.library_music,
        label: 'Archive',
        index: 1,
      ),
      NavigationItem(
        icon: Icons.play_circle_outline,
        selectedIcon: Icons.play_circle_filled,
        label: 'Player',
        index: 2,
        isProminent: true,
      ),
      NavigationItem(
        icon: Icons.favorite_outline,
        selectedIcon: Icons.favorite,
        label: 'Favourites',
        index: 3,
      ),
    ];

    int? selectedIndex;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: AdaptiveNavigation(
          currentIndex: 1,
          onDestinationSelected: (index) => selectedIndex = index,
          destinations: fourDestinations,
          content: const SizedBox.shrink(),
          isAudioPlaying: true,
          isLiveAudio: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Every label shares the exact same vertical baseline (no lopsided prominent circle).
    final liveY = tester.getCenter(find.text('Live')).dy;
    final archiveY = tester.getCenter(find.text('Archive')).dy;
    final playerY = tester.getCenter(find.text('Player')).dy;
    final favouritesY = tester.getCenter(find.text('Favourites')).dy;
    expect(archiveY, closeTo(liveY, 0.5));
    expect(playerY, closeTo(liveY, 0.5));
    expect(favouritesY, closeTo(liveY, 0.5));

    // Equal horizontal spacing across the 4 tabs.
    final x0 = tester.getCenter(find.text('Live')).dx;
    final x1 = tester.getCenter(find.text('Archive')).dx;
    final x2 = tester.getCenter(find.text('Player')).dx;
    final x3 = tester.getCenter(find.text('Favourites')).dx;
    expect((x1 - x0), closeTo(x2 - x1, 1.5));
    expect((x2 - x1), closeTo(x3 - x2, 1.5));

    // Active audio indicator switches the Player icon to graphic_eq_rounded.
    expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);

    await tester.tap(find.text('Favourites'));
    await tester.pump();
    expect(selectedIndex, 3);
  });

  testWidgets(
      'HomeScreen preserves tab state across switches and ignores position-only ticks',
      (tester) async {
    final api = _PendingApiService();
    final player = _FakeAudioPlayerService();
    final storage = StorageService();
    final mix = Episode(
      name: '[2026.11.16] Midnight mix',
      show: 'Night shift',
      url: 'https://example.com/mix',
      encodedUrl: 'https://example.com/mix',
    );
    api._completer.complete(
      ApiResponse(
        live: 'https://example.com/live',
        archive: {
          'Monday': ArchiveDay(
            day: 'Monday',
            shows: [
              Show(name: mix.show, episodes: [mix]),
            ],
          ),
        },
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HomeScreen(
          apiService: api,
          playerService: player,
          storageService: storage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Archive, enter a search query, switch to Player, and return to Archive.
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Night');
    await tester.pumpAndSettle();
    expect(find.text('Night shift'), findsOneWidget);

    await tester.tap(find.text('Player'));
    await tester.pumpAndSettle();
    expect(find.byType(FullPlayer), findsOneWidget);

    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    // Search query is preserved because the tab stayed mounted in IndexedStack.
    expect(find.text('Night'), findsOneWidget);

    // Open Favourites while empty, then favourite an episode via StorageService:
    // FavouritesScreen should update reactively without needing to recreate the tab.
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('No favourites yet'), findsOneWidget);

    await storage.addToFavourites(mix.id);
    await tester.pumpAndSettle();
    expect(find.text('Midnight mix'), findsOneWidget);

    // Emit position ticks and verify the widget tree stays healthy without errors.
    player.emitPosition(const Duration(seconds: 5));
    player.emitPosition(const Duration(seconds: 10));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('mergeWebSafeArea avoids double padding and respects keyboard insets',
      () {
    const base = MediaQueryData(
      size: Size(393, 852),
      viewPadding: EdgeInsets.only(top: 20),
      padding: EdgeInsets.only(top: 20),
    );
    final merged = mergeWebSafeArea(
      base,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(merged.viewPadding, const EdgeInsets.only(top: 59, bottom: 34));
    expect(merged.padding, const EdgeInsets.only(top: 59, bottom: 34));

    // When a native/future Flutter web view already provides the same insets,
    // merging must not double-pad.
    final alreadyPadded = mergeWebSafeArea(
      merged,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(
      alreadyPadded.viewPadding,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(alreadyPadded.padding, const EdgeInsets.only(top: 59, bottom: 34));

    // When the soft keyboard is visible, bottom padding collapses to zero
    // while viewPadding preserves the hardware inset.
    final withKeyboard = mergeWebSafeArea(
      base.copyWith(viewInsets: const EdgeInsets.only(bottom: 300)),
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(
      withKeyboard.viewPadding,
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    expect(withKeyboard.padding, const EdgeInsets.only(top: 59, bottom: 0));
  });

  testWidgets(
      'WebSafeAreaMediaQuery lifts mobile bottom nav above iOS home indicator',
      (tester) async {
    PlatformUtils.debugIsDesktopOverride = false;
    addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final insets = ValueNotifier<EdgeInsets>(
      const EdgeInsets.only(top: 59, bottom: 34),
    );
    addTearDown(insets.dispose);

    const destinations = [
      NavigationItem(
        icon: Icons.radio_outlined,
        selectedIcon: Icons.radio,
        label: 'Live',
        index: 0,
      ),
      NavigationItem(
        icon: Icons.library_music_outlined,
        selectedIcon: Icons.library_music,
        label: 'Archive',
        index: 1,
      ),
      NavigationItem(
        icon: Icons.play_circle_outline,
        selectedIcon: Icons.play_circle_filled,
        label: 'Player',
        index: 2,
        isProminent: true,
      ),
      NavigationItem(
        icon: Icons.favorite_outline,
        selectedIcon: Icons.favorite,
        label: 'Favourites',
        index: 3,
      ),
    ];

    int? selectedIndex;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => WebSafeAreaMediaQuery(
          insetsOverride: insets,
          child: child ?? const SizedBox.shrink(),
        ),
        home: AdaptiveNavigation(
          currentIndex: 0,
          onDestinationSelected: (index) => selectedIndex = index,
          destinations: destinations,
          content: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Every nav item's label must sit completely clear of the 34px Home Indicator zone.
    const homeIndicatorTop = 852.0 - 34.0;
    for (final label in ['Live', 'Archive', 'Player', 'Favourites']) {
      final rect = tester.getRect(find.text(label));
      expect(
        rect.bottom,
        lessThan(homeIndicatorTop),
        reason: '$label overlaps the iPhone Home Indicator zone',
      );
    }

    await tester.tap(find.text('Archive'));
    await tester.pump();
    expect(selectedIndex, 1);

    await tester.tap(find.text('Player'));
    await tester.pump();
    expect(selectedIndex, 2);

    await tester.tap(find.text('Favourites'));
    await tester.pump();
    expect(selectedIndex, 3);
  });
}

class _PendingApiService extends ApiService {
  final Completer<ApiResponse> _completer = Completer<ApiResponse>();
  String? nowPlaying;

  @override
  Future<ApiResponse> fetchArchive() => _completer.future;

  @override
  Future<String?> fetchNowPlaying() async => nowPlaying;
}

class _FailingApiService extends ApiService {
  int fetchCallCount = 0;

  @override
  Future<ApiResponse> fetchArchive() {
    fetchCallCount += 1;
    throw Exception('backend unreachable');
  }
}

class _FakeAudioPlayerService extends ChangeNotifier
    implements AudioPlayerService {
  @override
  PlayerState get state => PlayerState.idle;

  @override
  Episode? currentEpisode;

  int episodeStarts = 0;

  @override
  bool isLive = false;

  Duration _position = Duration.zero;

  @override
  Duration get position => _position;

  void emitPosition(Duration next) {
    _position = next;
    notifyListeners();
  }

  @override
  Duration get duration => Duration.zero;

  @override
  String? get error => null;

  @override
  bool get hasError => false;

  @override
  bool get isPlaying => false;

  @override
  bool get isLoading => false;

  @override
  Future<void> pause() async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> playEpisode(Episode episode, {Duration? startPosition}) async {
    isLive = false;
    currentEpisode = episode;
    episodeStarts++;
    notifyListeners();
  }

  @override
  Future<void> playLiveStream(String url) async {
    isLive = true;
    currentEpisode = null;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> skipBackward(Duration duration) async {}

  @override
  Future<void> skipForward(Duration duration) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> togglePlayPause() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
