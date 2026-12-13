import 'package:bassdrive_radio/ui/player/player_primitives.dart';
import 'package:bassdrive_radio/utils/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Shortwave poster leaves room for controls on compact screens', () {
    final phone = PlayerLayoutScale.forViewport(390, 720);
    final compact = PlayerLayoutScale.forViewport(320, 480);
    final desktop = PlayerLayoutScale.forViewport(620, 1080);
    expect(compact.posterHeight(archive: false),
        lessThan(phone.posterHeight(archive: false)));
    expect(phone.posterHeight(archive: true),
        lessThan(phone.posterHeight(archive: false)));
    expect(desktop.posterHeight(archive: false), 440);
  });

  testWidgets('LiveBadge renders ready state when idle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Center(
            child: LiveBadge(isPlaying: false, isReadyState: true),
          ),
        ),
      ),
    );

    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets('TimelineProgressRow hides for live playback', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: TimelineProgressRow(
            viewState: const PlayerViewState(
              isPlaying: true,
              isLoading: false,
              isLive: true,
              hasContent: true,
              title: 'Bassdrive Live',
              subtitle: '24/7 Drum & Bass Radio',
              position: Duration(seconds: 10),
              duration: Duration(minutes: 1),
            ),
            scale: PlayerLayoutScale.forViewport(390, 720),
            onSeek: (_) {},
          ),
        ),
      ),
    );

    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('TransportCluster shows skip controls for archive state',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: TransportCluster(
            viewState: const PlayerViewState(
              isPlaying: false,
              isLoading: false,
              isLive: false,
              hasContent: true,
              title: 'Episode 01',
              subtitle: 'Show Name',
              position: Duration.zero,
              duration: Duration(minutes: 3),
            ),
            scale: PlayerLayoutScale.forViewport(390, 720),
            onPrimaryPressed: () {},
            onSkipBack: () {},
            onSkipForward: () {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.replay_10), findsOneWidget);
    expect(find.byIcon(Icons.forward_10), findsOneWidget);
  });
}
