import 'package:flutter/material.dart';

import '../ui/player/speaker_cone.dart';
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
  final bool isAudioPlaying;
  final bool isLiveAudio;

  const AdaptiveNavigation({
    super.key,
    required this.currentIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.content,
    this.bottomDock,
    this.isAudioPlaying = false,
    this.isLiveAudio = false,
  });

  @override
  Widget build(BuildContext context) {
    final useDesktopLayout = PlatformUtils.isDesktop ||
        (PlatformUtils.isWeb && MediaQuery.sizeOf(context).width >= 768);
    if (useDesktopLayout) {
      return _DesktopLayout(
        currentIndex: currentIndex,
        onDestinationSelected: onDestinationSelected,
        destinations: destinations,
        content: content,
        bottomDock: bottomDock,
        isAudioPlaying: isAudioPlaying,
        isLiveAudio: isLiveAudio,
      );
    }

    return _MobileLayout(
      currentIndex: currentIndex,
      onDestinationSelected: onDestinationSelected,
      destinations: destinations,
      content: content,
      bottomDock: bottomDock,
      isAudioPlaying: isAudioPlaying,
      isLiveAudio: isLiveAudio,
    );
  }
}

class _DesktopLayout extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationItem> destinations;
  final Widget content;
  final Widget? bottomDock;
  final bool isAudioPlaying;
  final bool isLiveAudio;

  const _DesktopLayout({
    required this.currentIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.content,
    this.bottomDock,
    this.isAudioPlaying = false,
    this.isLiveAudio = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigationTheme = theme.extension<NavigationChromeTheme>() ??
        NavigationChromeTheme.standard();

    return Scaffold(
      backgroundColor: AppColors.backgroundDeep,
      body: Row(
        children: [
          Container(
            width: 264,
            decoration: BoxDecoration(
              color: navigationTheme.sidebarBackground,
              border: Border(
                right: BorderSide(color: navigationTheme.sidebarBorder),
              ),
            ),
            child: SafeArea(
              right: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xl,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: Row(
                      children: [
                        SpeakerCone(
                          size: 38,
                          isPlaying: isAudioPlaying,
                          accent: isLiveAudio
                              ? AppColors.onAir
                              : AppColors.signal,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bassdrive',
                                style: AppTypography.display(
                                  size: 34,
                                  weight: FontWeight.w900,
                                  height: 0.92,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Worldwide drum & bass',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    child: Divider(),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        for (final destination in destinations)
                          _SidebarItem(
                            destination: destination,
                            isSelected: currentIndex == destination.index,
                            radius: navigationTheme.itemRadius,
                            activeBackground:
                                navigationTheme.activeItemBackground,
                            onTap: () =>
                                onDestinationSelected(destination.index),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: AppColors.background,
              child: Column(
                children: [
                  Expanded(child: ReadableWidth(child: content)),
                  if (bottomDock != null) ReadableWidth(child: bottomDock!),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.isSelected,
    required this.radius,
    required this.activeBackground,
    required this.onTap,
  });

  final NavigationItem destination;
  final bool isSelected;
  final double radius;
  final Color activeBackground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = isSelected || destination.isProminent
        ? AppColors.signal
        : AppColors.textMuted;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      child: Material(
        color: isSelected ? activeBackground : Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: isSelected ? AppColors.signal : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 12,
            ),
            child: Row(
              children: [
                Icon(
                  isSelected && destination.selectedIcon != null
                      ? destination.selectedIcon
                      : destination.icon,
                  color: iconColor,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    destination.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileLayout extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationItem> destinations;
  final Widget content;
  final Widget? bottomDock;
  final bool isAudioPlaying;
  final bool isLiveAudio;

  const _MobileLayout({
    required this.currentIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.content,
    this.bottomDock,
    this.isAudioPlaying = false,
    this.isLiveAudio = false,
  });

  @override
  Widget build(BuildContext context) {
    final navigationTheme = Theme.of(context).extension<NavigationChromeTheme>() ??
        NavigationChromeTheme.standard();

    return Scaffold(
      body: content,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (bottomDock != null) bottomDock!,
          _MobileBottomNav(
            currentIndex: currentIndex,
            destinations: destinations,
            onDestinationSelected: onDestinationSelected,
            navigationTheme: navigationTheme,
            isAudioPlaying: isAudioPlaying,
            isLiveAudio: isLiveAudio,
          ),
        ],
      ),
    );
  }
}

class _MobileBottomNav extends StatelessWidget {
  const _MobileBottomNav({
    required this.currentIndex,
    required this.destinations,
    required this.onDestinationSelected,
    required this.navigationTheme,
    required this.isAudioPlaying,
    required this.isLiveAudio,
  });

  final int currentIndex;
  final List<NavigationItem> destinations;
  final ValueChanged<int> onDestinationSelected;
  final NavigationChromeTheme navigationTheme;
  final bool isAudioPlaying;
  final bool isLiveAudio;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.backgroundDeep,
        border: Border(top: BorderSide(color: AppColors.outline)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs,
            6,
            AppSpacing.xs,
            0,
          ),
          child: Row(
            children: [
              for (final destination in destinations)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: _MobileNavItem(
                      destination: destination,
                      isSelected: destination.index == currentIndex,
                      activeBackground: navigationTheme.activeItemBackground,
                      isAudioPlaying: isAudioPlaying,
                      isLiveAudio: isLiveAudio,
                      onTap: () => onDestinationSelected(destination.index),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileNavItem extends StatelessWidget {
  const _MobileNavItem({
    required this.destination,
    required this.isSelected,
    required this.activeBackground,
    required this.isAudioPlaying,
    required this.isLiveAudio,
    required this.onTap,
  });

  final NavigationItem destination;
  final bool isSelected;
  final Color activeBackground;
  final bool isAudioPlaying;
  final bool isLiveAudio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showPlayingSignal = destination.isProminent && isAudioPlaying;
    final signalColor = isLiveAudio ? AppColors.onAir : AppColors.signal;
    final IconData iconData;
    if (showPlayingSignal) {
      iconData = Icons.graphic_eq_rounded;
    } else if (isSelected && destination.selectedIcon != null) {
      iconData = destination.selectedIcon!;
    } else {
      iconData = destination.icon;
    }

    final Color iconColor;
    if (isSelected) {
      iconColor = AppColors.signal;
    } else if (showPlayingSignal) {
      iconColor = signalColor;
    } else {
      iconColor = AppColors.textMuted;
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: destination.label,
      child: AnimatedContainer(
        duration: AppMotion.quick,
        curve: AppMotion.entranceCurve,
        height: 54,
        decoration: BoxDecoration(
          color: isSelected ? activeBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(
            color: isSelected
                ? AppColors.signal.withValues(alpha: 0.30)
                : Colors.transparent,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadii.md),
            splashColor: AppColors.signalSurface,
            highlightColor: Colors.transparent,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: AppMotion.quick,
                  curve: AppMotion.entranceCurve,
                  width: isSelected ? 20 : 0,
                  height: 2.5,
                  margin: const EdgeInsets.only(bottom: 5),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.signal : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
                SizedBox(
                  width: 24,
                  height: 22,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Icon(iconData, size: 22, color: iconColor),
                      if (showPlayingSignal && !isSelected)
                        Positioned(
                          top: -2,
                          right: -4,
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: signalColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: signalColor.withValues(alpha: 0.65),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    destination.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      height: 1.1,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
