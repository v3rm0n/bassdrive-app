import 'package:flutter/material.dart';

import '../ui/player/shortwave_wordmark.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/component_theme_extensions.dart';
import '../utils/platform_utils.dart';
import 'readable_width.dart';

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

  @override
  Widget build(BuildContext context) {
    final desktop = (PlatformUtils.isDesktop || PlatformUtils.isWeb) &&
        MediaQuery.sizeOf(context).width >= 720;
    final chrome = Theme.of(context).extension<NavigationChromeTheme>() ??
        NavigationChromeTheme.standard();
    if (!desktop) {
      return Scaffold(
        body: content,
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          if (bottomDock != null) bottomDock!,
          const Divider(),
          SafeArea(
              top: false,
              minimum: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                for (final item in destinations)
                  Expanded(child: _destination(context, item, false, chrome)),
              ])),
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
                        _destination(context, item, true, chrome),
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

  Widget _destination(BuildContext context, NavigationItem item, bool desktop,
      NavigationChromeTheme chrome) {
    final active = currentIndex == item.index;
    final playing = item.isProminent && isAudioPlaying;
    final color = active ? AppColors.signal : AppColors.textSecondary;
    final icon = Icon(
        playing
            ? Icons.graphic_eq_rounded
            : active
                ? item.selectedIcon ?? item.icon
                : item.icon,
        color: playing && isLiveAudio && !active ? AppColors.onAir : color,
        size: 23);
    final text = Text(item.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: desktop ? 15 : 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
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
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [icon, const SizedBox(height: 4), text])),
        ),
      ),
    );
  }
}
