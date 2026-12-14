import 'package:flutter/material.dart';

import '../ui/player/shortwave_wordmark.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/component_theme_extensions.dart';
import '../ui/theme/interaction.dart';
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
    final active = currentIndex == item.index;
    final playing = item.isProminent && isAudioPlaying;
    final live = playing && isLiveAudio && !active;
    final icon = playing
        ? Icons.graphic_eq_rounded
        : active
            ? item.selectedIcon ?? item.icon
            : item.icon;
    void select() => onDestinationSelected(item.index);
    if (sunDistance == null) {
      return SidebarAction(
          icon: icon,
          label: item.label,
          onTap: select,
          active: active,
          live: live);
    }
    // Keep the glyph legible as the sun crosses intermediate destinations.
    return Semantics(
      button: true,
      selected: active,
      child: AppInkWell(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(chrome.itemRadius)),
        onTap: select,
        child: Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 3),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedSlide(
              offset: active ? const Offset(0, -.125) : Offset.zero,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppMotion.quick,
              curve: AppMotion.entranceCurve,
              child: Icon(icon,
                  size: 24,
                  color: sunDistance < 18
                      ? AppColors.onSignal
                      : live
                          ? AppColors.onAir
                          : AppColors.textPrimary),
            ),
            const SizedBox(height: 12),
            Text(item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color:
                        active ? AppColors.signal : AppColors.textSecondary)),
          ]),
        ),
      ),
    );
  }
}

/// Destinations and sheet actions share the same alignment and state shape.
class SidebarAction extends StatelessWidget {
  const SidebarAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap,
      this.active = false,
      this.live = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chrome = theme.extension<NavigationChromeTheme>() ??
        NavigationChromeTheme.standard();
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(chrome.itemRadius));
    final color = active ? AppColors.signal : AppColors.textSecondary;
    return Semantics(
      button: true,
      selected: active,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Material(
          color: active ? chrome.activeItemBackground : Colors.transparent,
          shape: shape,
          child: AppInkWell(
            shape: shape,
            onTap: onTap,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12.5),
              child: Row(children: [
                Icon(icon, size: 23, color: live ? AppColors.onAir : color),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 15,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: color))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
