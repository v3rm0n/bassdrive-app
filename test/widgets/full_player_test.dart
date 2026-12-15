import 'dart:ui' show PointerDeviceKind;

import 'package:bassdrive_radio/models/episode.dart';
import 'package:bassdrive_radio/models/listening_progress.dart';
import 'package:bassdrive_radio/models/scheduled_show.dart';
import 'package:bassdrive_radio/screens/listening_stats_screen.dart';
import 'package:bassdrive_radio/services/audio_player_service.dart';
import 'package:bassdrive_radio/services/download_service.dart';
import 'package:bassdrive_radio/services/storage_service.dart';
import 'package:bassdrive_radio/ui/player/player_hero_cover.dart';
import 'package:bassdrive_radio/ui/player/timeline_progress_row.dart';
import 'package:bassdrive_radio/ui/player/volume_control.dart';
import 'package:bassdrive_radio/ui/theme/app_theme_tokens.dart';
import 'package:bassdrive_radio/utils/platform_utils.dart';
import 'package:bassdrive_radio/utils/theme.dart';
import 'package:bassdrive_radio/widgets/action_strip.dart';
import 'package:bassdrive_radio/widgets/episode_list_item.dart';
import 'package:bassdrive_radio/widgets/full_player.dart';
import 'package:bassdrive_radio/widgets/mini_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_player_queue.dart';

Future<void> _selectOption(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Player options'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
}

void main() {
  setUpAll(() async {
    AppTheme.darkTheme;
    await GoogleFonts.pendingFonts();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().initialize();
  });

  testWidgets('Radio artwork reaches the top and the header clears the notch',
      (tester) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 186, bottom: 102);
    addTearDown(tester.view.reset);

    for (final state in [
      PlayerState.idle,
      PlayerState.playing,
      PlayerState.paused
    ]) {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: _FakeAudioPlayerService(
              isLive: state != PlayerState.idle, state: state),
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
        ),
      ));
      expect(tester.getTopLeft(find.byType(PlayerHeroCover)).dy, 0);
      final menu = tester.getRect(find.byTooltip('Player options'));
      expect(menu.top, inInclusiveRange(62, 68));
      expect(tester.getCenter(find.text('BASSDRIVE')).dy,
          closeTo(menu.center.dy, 1));
      expect(find.text('Ready'), findsNothing);
      expect(find.text('On air'), findsNothing);
      expect(find.text('Paused'), findsNothing);
    }
  });

  testWidgets(
      'the poster only attributes a scheduled show to matching metadata',
      (tester) async {
    final now = DateTime.now();
    final player = _FakeAudioPlayerService(isLive: true);
    Future<void> display(String title) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: player,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
          nowPlaying: title,
          schedule: [
            ScheduledShow(
              name: 'Night shift',
              location: 'Prague',
              start: now.subtract(const Duration(minutes: 15)),
              end: now.add(const Duration(hours: 1)),
            ),
          ],
        ),
      ));
      await tester.pump();
    }

    await display('Night shift - DJ One');
    expect(find.text('NIGHT SHIFT'), findsOneWidget);
    expect(find.text('with DJ One'), findsOneWidget);
    expect(find.textContaining('PRAGUE'), findsOneWidget);

    await display('Artist - New track');
    expect(find.text('ARTIST - NEW TRACK'), findsOneWidget);
    expect(find.text('with New track'), findsNothing);
    expect(find.textContaining('PRAGUE'), findsNothing);
  });

  testWidgets(
      'Radio fits the show name beside Play and keeps the full host credit',
      (tester) async {
    tester.view.physicalSize = const Size(1206, 2622);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    const host = 'DJ One, DJ Two and special guests from the Sunday sessions';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: FullPlayer(
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
        liveStreamUrl: 'https://example.com/live',
        nowPlaying: 'Drumobsession Dec 8 – Hosted By $host',
      ),
    ));
    await tester.pumpAndSettle();

    final title = find.text('DRUMOBSESSION DEC 8');
    final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: title, matching: find.byType(RichText)));
    final word = paragraph.getBoxesForSelection(const TextSelection(
        baseOffset: 0, extentOffset: 'DRUMOBSESSION'.length));
    expect(word.map((box) => box.top).toSet(), hasLength(1));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.getRect(title).right,
        lessThan(tester.getRect(find.byIcon(Icons.play_arrow)).left));
    final credit =
        tester.renderObject<RenderParagraph>(find.text('Hosted by $host'));
    expect(credit.didExceedMaxLines, isFalse);
  });

  testWidgets(
      'compact live poster keeps controls reachable at large text sizes',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player =
        _FakeAudioPlayerService(isLive: true, state: PlayerState.playing);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: MediaQuery(
        data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.8),
            disableAnimations: true),
        child: FullPlayer(
          playerService: player,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
          nowPlaying: 'The very long title of a live broadcast',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final title = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.text('THE VERY LONG TITLE OF A LIVE BROADCAST'),
        matching: find.byType(RichText)));
    expect(title.didExceedMaxLines, isFalse);
    final queue = find.byTooltip('Up Next');
    await tester.ensureVisible(queue);
    expect(queue.hitTestable(), findsOneWidget);
    expect(find.byTooltip('Save moment'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Radio shows the next broadcast and opens the schedule',
      (tester) async {
    final start = DateTime.now().toUtc().add(const Duration(hours: 1));
    await tester.pumpWidget(MaterialApp(
      home: FullPlayer(
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
        liveStreamUrl: 'https://example.com/live',
        schedule: [
          ScheduledShow(
            name: 'Test broadcast',
            start: start,
            end: start.add(const Duration(hours: 2)),
            location: 'London, UK',
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('UP NEXT'), findsOneWidget);
    expect(find.text('Test broadcast'), findsOneWidget);
    await tester.tap(find.byTooltip('Broadcast schedule'));
    await tester.pumpAndSettle();

    expect(find.text('Broadcast schedule'), findsOneWidget);
    expect(find.text('Test broadcast'), findsNWidgets(2));
    expect(find.text('London, UK'), findsOneWidget);
  });

  testWidgets('Tapping UpcomingBroadcast opens the broadcast schedule sheet',
      (tester) async {
    final start = DateTime.now().toUtc().add(const Duration(minutes: 45));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: FullPlayer(
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
        liveStreamUrl: 'https://example.com/live',
        schedule: [
          ScheduledShow(
            name: 'Late Night DnB',
            start: start,
            end: start.add(const Duration(hours: 2)),
            location: 'Brighton, UK',
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Late Night DnB'));
    await tester.pumpAndSettle();

    expect(find.text('Broadcast schedule'), findsOneWidget);
    expect(find.text('Brighton, UK'), findsOneWidget);
  });

  for (final mini in [false, true]) {
    testWidgets('${mini ? 'MiniPlayer' : 'FullPlayer'} desktop volume controls',
        (tester) async {
      PlatformUtils.debugIsDesktopOverride = true;
      addTearDown(() => PlatformUtils.debugIsDesktopOverride = null);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 760);
      addTearDown(tester.view.reset);
      final player = _FakeAudioPlayerService(currentEpisode: _archiveEpisode);
      var opens = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: mini
            ? Scaffold(
                body: MiniPlayer(
                storageService: StorageService(),
                playerService: player,
                onTap: () => opens++,
              ))
            : FullPlayer(
                playerService: player,
                storageService: StorageService(),
                liveStreamUrl: 'https://example.com/live',
              ),
      ));
      await tester.pumpAndSettle();

      final controls = find.byType(VolumeControl);
      final slider =
          find.descendant(of: controls, matching: find.byType(Slider));
      await tester.ensureVisible(slider);
      expect(tester.getSize(slider).height, greaterThanOrEqualTo(44));
      await tester.tap(slider);
      await tester.pump();
      expect(player.volume, closeTo(0.5, 0.02));
      expect(find.text('50 %'), mini ? findsNothing : findsOneWidget);
      expect(opens, 0);

      await tester.tap(find.byTooltip('Mute'));
      await tester.pump();
      expect(player.isMuted, isTrue);
      expect(tester.widget<Slider>(slider).value, 0.0);
      expect(find.text('0 %'), mini ? findsNothing : findsOneWidget);
      await tester.tap(find.byTooltip('Unmute'));
      await tester.pump();
      expect(player.isMuted, isFalse);
      expect(tester.widget<Slider>(slider).value, player.volume);
      await tester.drag(slider, Offset(tester.getSize(slider).width, 0));
      await tester.pumpAndSettle();
      expect(player.volume, 1);
      expect(find.text('100 %'), mini ? findsNothing : findsOneWidget);
      expect(opens, 0);

      if (mini) {
        tester.view.physicalSize = const Size(719, 760);
        await tester.pump();
        expect(controls, findsNothing);
        tester.view.physicalSize = const Size(720, 760);
        await tester.pump();
        expect(controls, findsOneWidget);
      }

      PlatformUtils.debugIsDesktopOverride = false;
      tester.view.physicalSize = const Size(890, 760);
      await tester.pump();
      expect(controls, findsNothing);
    });
  }

  testWidgets('compact volume shows the current level on hover and focus',
      (tester) async {
    final player = _FakeAudioPlayerService(currentEpisode: _archiveEpisode)
      ..volume = .68;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 148,
            child: ListenableBuilder(
              listenable: player,
              builder: (_, __) => VolumeControl(playerService: player),
            ),
          ),
        ),
      ),
    ));
    final slider = find.byType(Slider);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    expect(find.text('68%'), findsNothing);
    await mouse.moveTo(tester.getCenter(slider));
    await tester.pumpAndSettle();
    expect(find.text('68%'), findsOneWidget);
    await player.toggleMute();
    await tester.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('0%'), findsNothing);

    await player.toggleMute();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Mute
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Volume
    await tester.pumpAndSettle();
    expect(find.text('68%'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(player.volume, greaterThan(.68));
    expect(find.text('${(player.volume * 100).round()}%'), findsOneWidget);
  });

  for (final target in ['archive player', 'live player', 'episode menu']) {
    testWidgets('copies the playback link from the $target', (tester) async {
      const liveUrl = 'https://example.com/live';
      const archivePath = 'archives.bassdrivearchive.com/Show/Mix%20One.mp3';
      final episode = Episode(
        name: 'Mix One',
        show: 'Show',
        url: 'http://archives.bassdrivearchive.com/Show/Mix One.mp3',
        encodedUrl: 'http://$archivePath',
      );
      final live = target == 'live player';
      final player = _FakeAudioPlayerService(
        isLive: live,
        currentEpisode: live ? null : episode,
      );
      final clipboard = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));

      if (target == 'episode menu') {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: EpisodeListItem(
              episode: episode,
              playerService: player,
              storageService: StorageService(),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('More options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy link'));
      } else {
        await _pumpDownloadPlayer(tester, player, _FakeDownloadService());
        await tester.pumpAndSettle();
        await _selectOption(tester, 'Copy link');
      }

      await tester.pumpAndSettle();
      expect(clipboard, [live ? liveUrl : 'https://$archivePath']);
      expect(find.text(live ? 'Link copied' : 'Episode link copied'),
          findsOneWidget);
    });
  }

  testWidgets('episode menus feed the Up Next sheet and its queue controls',
      (tester) async {
    final player = _FakeAudioPlayerService();
    final storage = StorageService();
    final episodes = [
      for (final name in ['First mix', 'Second mix', 'Third mix'])
        Episode(
          name: name,
          show: 'Archive show',
          url: 'https://example.com/${Uri.encodeComponent(name)}',
          encodedUrl: 'https://example.com/${Uri.encodeComponent(name)}',
        ),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: Column(
          children: [
            for (final episode in episodes)
              EpisodeListItem(
                episode: episode,
                playerService: player,
                storageService: storage,
              ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final menus = find.byTooltip('More options');
    for (final (index, action) in [
      (0, 'Add to queue'),
      (1, 'Add to queue'),
      (2, 'Add to queue'),
      (1, 'Play next'),
    ]) {
      await tester.tap(menus.at(index));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }
    expect(find.text('Playing next'), findsOneWidget);
    expect(player.queue, [episodes[1], episodes[0], episodes[2]]);

    await _pumpDownloadPlayer(tester, player, _FakeDownloadService());
    await tester.pumpAndSettle();
    final upNext = find.byTooltip('Up Next');
    expect(find.descendant(of: upNext, matching: find.text('3')), findsOne);
    await tester.tap(upNext);
    await tester.pumpAndSettle();
    expect(find.text('Up Next'), findsOneWidget);

    Finder queueRow(Episode episode) => find.ancestor(
          of: find.text(episode.title),
          matching: find.byType(ListTile),
        );
    final firstHandle = find.descendant(
      of: queueRow(episodes[1]),
      matching: find.byTooltip('Reorder episode'),
    );
    final drag = await tester.startGesture(tester.getCenter(firstHandle));
    await drag.moveBy(const Offset(0, 40));
    await tester.pumpAndSettle();
    await drag.moveBy(const Offset(0, 110));
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(player.queue, [episodes[0], episodes[1], episodes[2]]);

    await tester.tap(find.descendant(
      of: queueRow(episodes[2]),
      matching: find.byTooltip('Remove from queue'),
    ));
    await tester.pumpAndSettle();
    expect(find.text(episodes[2].title), findsNothing);
    expect(player.queue, [episodes[0], episodes[1]]);

    await tester.tap(find.text(episodes[0].title));
    await tester.pump(const Duration(milliseconds: 300));
    expect(player.currentEpisode, episodes[0]);
    expect(player.queue, [episodes[1]]);

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(player.queue, isEmpty);
    expect(find.text('The queue is empty'), findsOneWidget);
    expect(find.text('When episode ends · Stop'), findsOneWidget);
    await storage.setEndOfEpisodeBehavior(EndOfEpisodeBehavior.handoffToLive);
    await tester.pump();
    expect(find.text('When episode ends · Switch to live'), findsOneWidget);
  });

  testWidgets('Settings selects and reflects when an episode ends',
      (tester) async {
    final storage = StorageService();
    await _pumpDownloadPlayer(
      tester,
      _FakeAudioPlayerService(),
      _FakeDownloadService(),
    );
    await _selectOption(tester, 'Settings');
    await tester.pumpAndSettle();

    expect(find.text('When episode ends'), findsOneWidget);
    final dropdown = find.byKey(const ValueKey('episode-end-menu'));
    expect(
        find.descendant(of: dropdown, matching: find.text('Stop')), findsOne);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    expect(find.text('Next in show'), findsOneWidget);
    expect(find.text('Switch to live'), findsOneWidget);
    final selected = find.widgetWithText(MenuItemButton, 'Stop');
    expect(
        find.descendant(
            of: selected, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(find.text('Next in show')));
    await tester.pumpAndSettle();
    expect(storage.endOfEpisodeBehavior, EndOfEpisodeBehavior.stop);
    expect(
        find.descendant(
            of: selected, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    await mouse.removePointer();
    await tester.tap(find.text('Next in show'));
    await tester.pumpAndSettle();

    expect(storage.endOfEpisodeBehavior, EndOfEpisodeBehavior.nextInShow);
    expect(find.descendant(of: dropdown, matching: find.text('Next in show')),
        findsOneWidget);
    expect(find.text('Switch to live'), findsNothing);
  });

  testWidgets('sleep timer selects a preset, extends it, and turns it off',
      (tester) async {
    final player = _FakeAudioPlayerService(isLive: true);
    await _pumpDownloadPlayer(tester, player, _FakeDownloadService());

    Future<void> openSheet() async {
      if (player.hasSleepTimer) {
        await tester.tap(find.byTooltip('Sleep timer'));
      } else {
        await _selectOption(tester, 'Sleep timer');
      }
      await tester.pumpAndSettle();
    }

    await openSheet();
    expect(find.text('Sleep timer'), findsOneWidget);
    expect(find.text('End of episode'), findsNothing);
    expect(find.text('+5 minutes'), findsNothing);
    expect(find.text('Turn off timer'), findsNothing);
    for (final minutes in [15, 30, 45, 60]) {
      expect(find.text('$minutes minutes'), findsOneWidget);
    }

    await tester.tap(find.text('60 minutes'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byIcon(Icons.bedtime), findsOneWidget);
    expect(find.text('1:00:00'), findsOneWidget);

    await openSheet();
    await tester.tap(find.text('+5 minutes'));
    await tester.pumpAndSettle();
    expect(find.text('1:05:00'), findsOneWidget);

    player.setSleepTimer(const Duration(minutes: 14, seconds: 32));
    await tester.pump();
    expect(find.text('14:32'), findsOneWidget);

    await openSheet();
    await tester.tap(find.text('Turn off timer'));
    await tester.pumpAndSettle();
    expect(find.text('14:32'), findsNothing);
    expect(find.byTooltip('Sleep timer'), findsNothing);
    await openSheet();
    expect(find.text('Sleep timer'), findsOneWidget);
  });

  testWidgets('sleep timer can stop at the end of an archive episode',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _FakeAudioPlayerService(currentEpisode: _archiveEpisode);
    await _pumpDownloadPlayer(tester, player, _FakeDownloadService());

    await _selectOption(tester, 'Sleep timer');
    await tester.pumpAndSettle();
    await tester.tap(find.text('End of episode'));
    await tester.pumpAndSettle();
    expect(player.sleepTimerEndOfEpisode, isTrue);
    expect(find.text('END'), findsOneWidget);
    expect(find.text('Switch to live'), findsOneWidget);

    await tester.tap(find.byTooltip('Sleep timer'));
    await tester.pumpAndSettle();
    expect(find.text('+5 minutes'), findsNothing);
    await tester.tap(find.text('Turn off timer'));
    await tester.pumpAndSettle();
    expect(find.text('END'), findsNothing);
    expect(player.hasSleepTimer, isFalse);
  });

  testWidgets('Settings changes auto-caching and confirms app state reset', (
    tester,
  ) async {
    final storage = StorageService();
    await storage.addToFavourites(_archiveEpisode.id);
    await _pumpDownloadPlayer(
      tester,
      _FakeAudioPlayerService(),
      _FakeDownloadService(),
    );

    await _selectOption(tester, 'Settings');
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);

    final autoCache = find.widgetWithText(
      SwitchListTile,
      'Auto-cache played episodes',
    );
    expect(tester.widget<SwitchListTile>(autoCache).value, isFalse);
    await tester.tap(autoCache);
    await tester.pumpAndSettle();
    expect(storage.autoDownloadEnabled, isTrue);
    expect(tester.widget<SwitchListTile>(autoCache).value, isTrue);

    final reset = find.text('Clear all app state');
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(find.text('Clear all app state?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(storage.isFavouriteSync(_archiveEpisode.id), isTrue);
    expect(storage.autoDownloadEnabled, isTrue);

    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(storage.isFavouriteSync(_archiveEpisode.id), isFalse);
    expect(storage.autoDownloadEnabled, isFalse);
    expect(tester.widget<SwitchListTile>(autoCache).value, isFalse);
  });

  testWidgets('Settings clears progress and links to listening stats', (
    tester,
  ) async {
    final storage = StorageService();
    await storage.addToFavourites(_archiveEpisode.id);
    await storage.saveProgress(
      ListeningProgress(
        episodeId: _archiveEpisode.id,
        episodeName: _archiveEpisode.name,
        showName: _archiveEpisode.show,
        position: const Duration(minutes: 5),
        lastPlayed: DateTime(2026, 12, 2),
      ),
    );
    await _pumpDownloadPlayer(
      tester,
      _FakeAudioPlayerService(),
      _FakeDownloadService(),
    );

    await _selectOption(tester, 'Settings');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear listening progress'));
    await tester.pumpAndSettle();
    expect(await storage.getProgress(_archiveEpisode.id), isNotNull);
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(await storage.getProgress(_archiveEpisode.id), isNull);
    expect(storage.isFavouriteSync(_archiveEpisode.id), isTrue);

    await tester.tap(find.text('Listening stats'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(ListeningStatsScreen), findsOneWidget);
  });

  testWidgets('Switch to live appears only during archive playback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _FakeAudioPlayerService();
    const liveUrl = 'https://example.com/live';

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: FullPlayer(
        playerService: player,
        storageService: StorageService(),
        liveStreamUrl: liveUrl,
      ),
    ));

    final switchToLive = find.text('Switch to live');
    expect(switchToLive, findsNothing);
    expect(find.text('BROADCAST DECK'), findsNothing);
    expect(find.text('LIVE STREAM DECK'), findsNothing);
    await player.playEpisode(_archiveEpisode);
    await tester.pump();
    expect(switchToLive, findsOneWidget);

    final button = find.ancestor(
        of: switchToLive, matching: find.bySubtype<OutlinedButton>());
    final target = tester.getRect(button);
    expect(target.height, greaterThanOrEqualTo(kMinInteractiveDimension));
    for (final label in [find.text('FROM ARCHIVE'), switchToLive]) {
      final paragraph = tester.renderObject<RenderParagraph>(label);
      final boxes = paragraph.getBoxesForSelection(TextSelection(
          baseOffset: 0, extentOffset: paragraph.text.toPlainText().length));
      expect(boxes.map((box) => box.top).toSet(), hasLength(1));
    }

    // The padding above the visible outline should also tune in.
    await tester.tapAt(target.topCenter + const Offset(0, 2));
    await tester.pump();
    expect(player.playLiveCalls, 1);
    expect(player.lastLiveUrl, liveUrl);
    expect(switchToLive, findsNothing);
    expect(find.text('LIVE STREAM DECK'), findsNothing);
  });

  testWidgets('Switch to live is hidden without a live URL', (tester) async {
    final player = _FakeAudioPlayerService(
      currentEpisode: _archiveEpisode,
      state: PlayerState.paused,
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: FullPlayer(
        playerService: player,
        storageService: StorageService(),
        liveStreamUrl: null,
      ),
    ));

    expect(find.text('Switch to live'), findsNothing);
  });

  testWidgets('FullPlayer shows and clears the playback error banner', (
    tester,
  ) async {
    final player = _FakeAudioPlayerService(isLive: true);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: FullPlayer(
        playerService: player,
        storageService: StorageService(),
        liveStreamUrl: 'https://example.com/live',
      ),
    ));

    final errorIcon = find.byIcon(Icons.error_outline);
    const message = 'The live stream disconnected.';
    expect(errorIcon, findsNothing);
    player.setError(message);
    await tester.pump();
    expect(find.text(message), findsOneWidget);
    expect(tester.widget<Icon>(errorIcon).color, AppColors.error);

    player.setError(null);
    await tester.pump();
    expect(find.text(message), findsNothing);
    expect(errorIcon, findsNothing);
  });

  testWidgets('FullPlayer starts live stream from idle state', (tester) async {
    final playerService = _FakeAudioPlayerService();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: playerService,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    expect(playerService.playLiveCalls, 1);
    expect(playerService.lastLiveUrl, 'https://example.com/live');
  });

  testWidgets('FullPlayer shows archive progress labels', (tester) async {
    final playerService = _FakeAudioPlayerService(
      currentEpisode: Episode(
        name: '[2026.02.10] Late Night Session',
        show: 'Bassdrive Archive',
        url: 'https://example.com/original',
        encodedUrl: 'https://example.com/encoded',
      ),
      position: const Duration(minutes: 12),
      duration: const Duration(minutes: 58),
      state: PlayerState.paused,
      isLive: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: playerService,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
        ),
      ),
    );

    expect(find.text('12:00'), findsOneWidget);
    expect(find.text('58:00'), findsOneWidget);
  });

  testWidgets('FullPlayer renders archive timeline and skip controls', (
    tester,
  ) async {
    final playerService = _FakeAudioPlayerService(
      currentEpisode: Episode(
        name: '[2026.02.10] Late Night Session',
        show: 'Bassdrive Archive',
        url: 'https://example.com/original',
        encodedUrl: 'https://example.com/encoded',
      ),
      position: const Duration(minutes: 12),
      duration: const Duration(minutes: 58),
      state: PlayerState.paused,
      isLive: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: playerService,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(TimelineProgressRow),
        matching: find.byType(Slider),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.replay_10), findsOneWidget);
    expect(find.byIcon(Icons.forward_10), findsOneWidget);
  });

  testWidgets('FullPlayer primary control reflects loading and play states', (
    tester,
  ) async {
    final playerService = _FakeAudioPlayerService(
      state: PlayerState.loading,
      isLive: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: playerService,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsNothing);
    expect(find.byIcon(Icons.pause), findsNothing);

    playerService.setState(PlayerState.paused);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    playerService.setState(PlayerState.playing);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });

  testWidgets('FullPlayer toggles playback for loaded archive content', (
    tester,
  ) async {
    final playerService = _FakeAudioPlayerService(
      currentEpisode: Episode(
        name: '[2026.02.10] Late Night Session',
        show: 'Bassdrive Archive',
        url: 'https://example.com/original',
        encodedUrl: 'https://example.com/encoded',
      ),
      state: PlayerState.paused,
      isLive: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: FullPlayer(
          playerService: playerService,
          storageService: StorageService(),
          liveStreamUrl: 'https://example.com/live',
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    expect(playerService.togglePlayPauseCalls, 1);
    expect(playerService.playLiveCalls, 0);
  });

  testWidgets('FullPlayer offers manual downloads only for archive playback', (
    tester,
  ) async {
    final player = _FakeAudioPlayerService();
    final downloads = _FakeDownloadService();
    await _pumpDownloadPlayer(tester, player, downloads);

    final downloadButton = find.byTooltip('Download episode');
    expect(downloadButton, findsNothing);

    await player.playEpisode(_archiveEpisode);
    await player.pause();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.download_outlined), findsOneWidget);
    await tester.tap(downloadButton);
    expect(downloads.requests, [(_archiveEpisode, DownloadType.manual)]);

    await player.playLiveStream('https://example.com/live');
    await player.pause();
    await tester.pumpAndSettle();
    expect(downloadButton, findsNothing);
  });

  testWidgets('FullPlayer shows download progress, completion, and retry', (
    tester,
  ) async {
    final player = _FakeAudioPlayerService(
      currentEpisode: _archiveEpisode,
      state: PlayerState.paused,
    );
    final downloads = _FakeDownloadService();
    await _pumpDownloadPlayer(tester, player, downloads);

    downloads.update(_archiveEpisode.id, DownloadStatus.downloading, 0.42);
    await tester.pump();
    final indicator = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(indicator.value, 0.42);
    expect(indicator.strokeWidth, 2);
    expect(find.byTooltip('Downloading 42%'), findsOneWidget);

    downloads.update(_archiveEpisode.id, DownloadStatus.downloaded, 1);
    await tester.pump();
    expect(find.byIcon(Icons.download_done), findsOneWidget);
    final downloaded = find.ancestor(
      of: find.byTooltip('Downloaded'),
      matching: find.byType(StripAction),
    );
    expect(tester.widget<StripAction>(downloaded).onPressed, isNull);

    downloads.update(_archiveEpisode.id, DownloadStatus.error);
    await tester.pump();
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    await tester.tap(find.byTooltip('Download failed. Retry'));
    expect(downloads.requests, [(_archiveEpisode, DownloadType.manual)]);
  });

  testWidgets('manual downloads explain a full cache and allow retry',
      (tester) async {
    final player = _FakeAudioPlayerService(
      currentEpisode: _archiveEpisode,
      state: PlayerState.paused,
    );
    final downloads = _FakeDownloadService()..atLimit = true;
    await _pumpDownloadPlayer(tester, player, downloads);
    await tester.tap(find.byTooltip('Download episode'));
    await tester.pumpAndSettle();
    expect(find.text(DownloadService.storageLimitMessage), findsOneWidget);
    expect(find.byTooltip('Download failed. Retry'), findsOneWidget);
  });

  testWidgets('FullPlayer rebuilds only for visible download changes', (
    tester,
  ) async {
    final player = _FakeAudioPlayerService(
      currentEpisode: _archiveEpisode,
      state: PlayerState.paused,
    );
    final downloads = _FakeDownloadService()
      ..update(_archiveEpisode.id, DownloadStatus.downloading, 0.321);
    await _pumpDownloadPlayer(tester, player, downloads);
    await tester.pumpAndSettle();

    final scaffold = find.byType(Scaffold);
    final original = tester.widget<Scaffold>(scaffold);
    downloads.update('another episode', DownloadStatus.downloading, 0.8);
    await tester.pump();
    expect(tester.widget<Scaffold>(scaffold), same(original));

    downloads.update(_archiveEpisode.id, DownloadStatus.downloading, 0.329);
    await tester.pump();
    expect(tester.widget<Scaffold>(scaffold), same(original));

    downloads.update(_archiveEpisode.id, DownloadStatus.downloading, 0.34);
    await tester.pump();
    expect(find.byTooltip('Downloading 34%'), findsOneWidget);
  });

  testWidgets('row and player follow the same download across track changes',
      (tester) async {
    final player = _FakeAudioPlayerService(
      currentEpisode: _archiveEpisode,
      state: PlayerState.paused,
    );
    final downloads = _FakeDownloadService();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: Column(children: [
          EpisodeListItem(
            episode: _archiveEpisode,
            playerService: player,
            storageService: StorageService(),
            downloadService: downloads,
          ),
          Expanded(
            child: FullPlayer(
              playerService: player,
              storageService: StorageService(),
              downloadService: downloads,
              liveStreamUrl: 'https://example.com/live',
            ),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    downloads.update(_archiveEpisode.id, DownloadStatus.downloading, 0.41);
    await tester.pump();
    expect(find.byTooltip('Downloading 41%'), findsNWidgets(2));
    final indicators = find.byType(CircularProgressIndicator);
    final first = tester.widgetList(indicators).first;
    downloads.update('unrelated', DownloadStatus.downloading, 0.8);
    downloads.update(_archiveEpisode.id, DownloadStatus.downloading, 0.419);
    await tester.pump();
    expect(tester.widgetList(indicators).first, same(first));

    await player.playLiveStream('https://example.com/live');
    await player.pause();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Downloading 41%'), findsOneWidget);
    downloads.update(_archiveEpisode.id, DownloadStatus.error);
    await tester.pump();
    await tester.tap(find.byTooltip('Download failed. Retry'));
    expect(downloads.requests.single, (_archiveEpisode, DownloadType.manual));
    downloads.update(_archiveEpisode.id, DownloadStatus.downloaded, 1);
    await tester.pump();
    expect(find.byTooltip('Downloaded'), findsOneWidget);
    downloads.update(_archiveEpisode.id, DownloadStatus.notDownloaded);
    await tester.pump();
    expect(find.byTooltip('Download episode'), findsOneWidget);
  });

  testWidgets('Artwork menu tracks downloads and closes on retry',
      (tester) async {
    final downloads = _FakeDownloadService()
      ..update(_archiveEpisode.id, DownloadStatus.downloaded, 1);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
          body: EpisodeListItem(
        episode: _archiveEpisode,
        feed: true,
        playerService: _FakeAudioPlayerService(),
        storageService: StorageService(),
        downloadService: downloads,
      )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.byType(StripAction), findsNothing);
    expect(tester.getTopLeft(find.text('Downloaded')).dx,
        tester.getTopLeft(find.text('Copy link')).dx);
    await tester.tap(find.text('Downloaded'));
    await tester.pumpAndSettle();
    expect(downloads.requests, isEmpty);
    downloads.update(_archiveEpisode.id, DownloadStatus.downloading, 0.41);
    await tester.pump();
    expect(find.text('41%'), findsOneWidget);
    downloads.update(_archiveEpisode.id, DownloadStatus.error);
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(downloads.requests.single, (_archiveEpisode, DownloadType.manual));
    expect(find.text('Copy link'), findsNothing);
  });

  testWidgets('FullPlayer switches listeners when its download service changes',
      (tester) async {
    final player = _FakeAudioPlayerService(
      currentEpisode: _archiveEpisode,
      state: PlayerState.paused,
    );
    final original = _FakeDownloadService();
    final replacement = _FakeDownloadService()
      ..update(_archiveEpisode.id, DownloadStatus.downloaded, 1);
    await _pumpDownloadPlayer(tester, player, original);
    expect(original.isListenedTo, isTrue);

    await _pumpDownloadPlayer(tester, player, replacement);
    expect(original.isListenedTo, isFalse);
    expect(replacement.isListenedTo, isTrue);
    expect(find.byTooltip('Downloaded'), findsOneWidget);

    replacement.update(_archiveEpisode.id, DownloadStatus.error);
    await tester.pump();
    expect(find.byTooltip('Download failed. Retry'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(replacement.isListenedTo, isFalse);
  });
}

final _archiveEpisode = Episode(
  name: '[2026.02.10] Late Night Session',
  show: 'Bassdrive Archive',
  url: 'https://example.com/original',
  encodedUrl: 'https://example.com/encoded',
);

Future<void> _pumpDownloadPlayer(
  WidgetTester tester,
  _FakeAudioPlayerService player,
  _FakeDownloadService downloads,
) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.darkTheme,
      home: FullPlayer(
        playerService: player,
        storageService: StorageService(),
        downloadService: downloads,
        liveStreamUrl: 'https://example.com/live',
      ),
    ),
  );
}

class _FakeDownloadService extends ChangeNotifier implements DownloadService {
  final _downloads = <String, DownloadProgress>{};
  final requests = <(Episode, DownloadType)>[];
  bool atLimit = false;

  @override
  Map<String, DownloadProgress> get downloadProgress => _downloads;

  @override
  DownloadStatus getManualDownloadStatus(String episodeId) =>
      getDownloadStatus(episodeId);

  bool get isListenedTo => hasListeners;

  void update(String episodeId, DownloadStatus status, [double progress = 0]) {
    _downloads[episodeId] = DownloadProgress(
      episodeId: episodeId,
      status: status,
      progress: progress,
    );
    notifyListeners();
  }

  @override
  DownloadStatus getDownloadStatus(String episodeId) =>
      _downloads[episodeId]?.status ?? DownloadStatus.notDownloaded;

  @override
  double getDownloadProgress(String episodeId) =>
      _downloads[episodeId]?.progress ?? 0;

  @override
  Future<void> downloadEpisode(
    Episode episode, {
    DownloadType type = DownloadType.manual,
  }) async {
    requests.add((episode, type));
    if (atLimit) {
      _downloads[episode.id] = DownloadProgress(
        episodeId: episode.id,
        status: DownloadStatus.error,
        error: DownloadService.storageLimitMessage,
      );
      notifyListeners();
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAudioPlayerService extends ChangeNotifier with FakePlayerQueue {
  _FakeAudioPlayerService({
    PlayerState state = PlayerState.idle,
    bool isLive = false,
    Episode? currentEpisode,
    Duration position = Duration.zero,
    Duration duration = Duration.zero,
  })  : _state = state,
        _isLive = isLive,
        _currentEpisode = currentEpisode,
        _position = position,
        _duration = duration;

  PlayerState _state;
  bool _isLive;
  Episode? _currentEpisode;
  Duration _position;
  final Duration _duration;
  String? _error;

  @override
  String? liveNowPlaying;

  @override
  void updateLiveMetadata(String? title) {
    liveNowPlaying = title;
    notifyListeners();
  }

  int playLiveCalls = 0;
  int togglePlayPauseCalls = 0;
  String? lastLiveUrl;

  @override
  Duration? sleepTimerRemaining;

  @override
  bool sleepTimerEndOfEpisode = false;

  @override
  bool get hasSleepTimer =>
      sleepTimerRemaining != null || sleepTimerEndOfEpisode;

  @override
  void setSleepTimer(Duration duration) {
    sleepTimerEndOfEpisode = false;
    sleepTimerRemaining = duration;
    notifyListeners();
  }

  @override
  void extendSleepTimer(Duration extra) {
    setSleepTimer((sleepTimerRemaining ?? Duration.zero) + extra);
  }

  @override
  void setSleepTimerEndOfEpisode() {
    sleepTimerRemaining = null;
    sleepTimerEndOfEpisode = true;
    notifyListeners();
  }

  @override
  void cancelSleepTimer() {
    sleepTimerRemaining = null;
    sleepTimerEndOfEpisode = false;
    notifyListeners();
  }

  @override
  PlayerState get state => _state;

  @override
  Episode? get currentEpisode => _currentEpisode;

  @override
  bool get isLive => _isLive;

  @override
  bool get isReconnecting => false;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  String? get error => _error;

  @override
  bool get hasError => _error != null;

  @override
  bool get isPlaying => _state == PlayerState.playing;

  @override
  bool get isLoading => _state == PlayerState.loading;

  @override
  Future<void> playLiveStream(String url) async {
    playLiveCalls += 1;
    lastLiveUrl = url;
    _isLive = true;
    _currentEpisode = null;
    _state = PlayerState.playing;
    notifyListeners();
  }

  @override
  Future<void> playEpisode(
    Episode episode, {
    Duration? startPosition,
    List<Episode>? showEpisodes,
  }) async {
    _currentEpisode = episode;
    _isLive = false;
    _position = startPosition ?? Duration.zero;
    _state = PlayerState.playing;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    _state = PlayerState.playing;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _state = PlayerState.paused;
    notifyListeners();
  }

  @override
  Future<void> togglePlayPause() async {
    togglePlayPauseCalls += 1;
    _state = isPlaying ? PlayerState.paused : PlayerState.playing;
    notifyListeners();
  }

  void setState(PlayerState state) {
    _state = state;
    notifyListeners();
  }

  void setError(String? error) {
    _error = error;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    _state = PlayerState.idle;
    notifyListeners();
  }

  @override
  Future<void> skipForward(Duration duration) async {
    _position += duration;
    notifyListeners();
  }

  @override
  Future<void> skipBackward(Duration duration) async {
    _position -= duration;
    if (_position.isNegative) {
      _position = Duration.zero;
    }
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
