import 'package:flutter/material.dart';

import '../ui/player/shortwave_wordmark.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/component_theme_extensions.dart';
import '../utils/platform_utils.dart';
import 'readable_width.dart';
import 'sunset_landscape.dart';

class NavigationItem {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final int index;
  final bool isProminent;

  const NavigationItem({
    required this.icon,
    this.selectedIcon,
    required this.label,
    required this.index,
    this.isProminent = false,
  });
}

class AdaptiveNavigation extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationItem> destinations;
  final Widget content;
  final Widget? bottomDock;
  final Widget? sidePlayer;
  final List<Widget> sidebarActions;
  final bool isAudioPlaying;
  final bool isLiveAudio;

  const AdaptiveNavigation({
    super.key,
    required this.currentIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.content,
    this.bottomDock,
    this.sidePlayer,
    this.sidebarActions = const [],
    this.isAudioPlaying = false,
    this.isLiveAudio = false,
  });

  static bool showsSidebar(BuildContext context) =>
      (PlatformUtils.isDesktop || PlatformUtils.isWeb) &&
      MediaQuery.sizeOf(context).width >= 720;

  @override
  Widget build(BuildContext context) {
    final desktop = showsSidebar(context);
    final chrome = Theme.of(context).extension<NavigationChromeTheme>() ??
        NavigationChromeTheme.standard();
    if (!desktop) {
      return Scaffold(
        body: content,
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          if (bottomDock != null) bottomDock!,
          SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 6),
            child: _mobileBar(context, chrome),
          ),
        ]),
      );
    }
    return Scaffold(
      body: Row(children: [
        SizedBox(
          width: 216,
          child: Material(
              color: chrome.sidebarBackground,
              child: SafeArea(
                  right: false,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 24),
                    children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
                          child: ShortwaveWordmark(
                              isPlaying: isAudioPlaying, size: 30)),
                      for (final item in destinations)
                        _destination(context, item, chrome),
                      ...sidebarActions,
                    ],
                  ))),
        ),
        VerticalDivider(width: 1, color: chrome.sidebarBorder),
        Expanded(
            child: Column(children: [
          Expanded(child: ReadableWidth(child: content)),
          if (bottomDock != null) ReadableWidth(child: bottomDock!),
        ])),
        if (sidePlayer != null) ...[
          const VerticalDivider(width: 1),
          SizedBox(
              width:
                  (MediaQuery.sizeOf(context).width * .31).clamp(360.0, 460.0),
              child: sidePlayer),
        ],
      ]),
    );
  }

  Widget _mobileBar(BuildContext context, NavigationChromeTheme chrome) {
    final selected =
        destinations.indexWhere((item) => item.index == currentIndex);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(builder: (context, constraints) {
      final tabWidth = constraints.maxWidth / destinations.length;
      return TweenAnimationBuilder<double>(
        tween: Tween(end: selected.toDouble()),
        duration: reduceMotion ? Duration.zero : AppMotion.regular,
        curve: AppMotion.entranceCurve,
        builder: (context, position, _) {
          return SunsetLandscape(
            sunCenter: (position + .5) * tabWidth,
            tabCount: destinations.length,
            child: Row(children: [
              for (final (slot, item) in destinations.indexed)
                Expanded(
                  child: _destination(context, item, chrome,
                      sunDistance: (position - slot).abs() * tabWidth),
                ),
            ]),
          );
        },
      );
    });
  }

  Widget _destination(
      BuildContext context, NavigationItem item, NavigationChromeTheme chrome,
      {double? sunDistance}) {
    final desktop = sunDistance == null;
    final active = currentIndex == item.index;
    final playing = item.isProminent && isAudioPlaying;
    final color = active ? AppColors.signal : AppColors.textSecondary;
    // Keep the glyph legible as the sun crosses intermediate destinations.
    final overSun = sunDistance != null && sunDistance < 18;
    final iconColor = playing && isLiveAudio && !active
        ? AppColors.onAir
        : desktop
            ? color
            : AppColors.textPrimary;
    final icon = Icon(
        playing
            ? Icons.graphic_eq_rounded
            : active
                ? item.selectedIcon ?? item.icon
                : item.icon,
        color: overSun ? AppColors.onSignal : iconColor,
        size: desktop ? 23 : 24);
    final text = Text(item.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: desktop ? 15 : 11.5,
            fontWeight: active || !desktop ? FontWeight.w700 : FontWeight.w500,
            color: color));
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: desktop && active
            ? chrome.activeItemBackground
            : Colors.transparent,
        borderRadius: BorderRadius.circular(chrome.itemRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onDestinationSelected(item.index),
          child: desktop
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    icon,
                    const SizedBox(width: 12),
                    Expanded(child: text)
                  ]))
              : Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 3),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedSlide(
                      offset: active ? const Offset(0, -.125) : Offset.zero,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : AppMotion.quick,
                      curve: AppMotion.entranceCurve,
                      child: icon,
                    ),
                    const SizedBox(height: 12),
                    text,
                  ])),
        ),
      ),
    );
  }
}
