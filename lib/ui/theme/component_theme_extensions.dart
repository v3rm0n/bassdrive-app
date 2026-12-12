import 'dart:ui';

import 'package:flutter/material.dart';

import 'app_theme_tokens.dart';

@immutable
class TransportControlTheme extends ThemeExtension<TransportControlTheme> {
  const TransportControlTheme({
    required this.primaryBackground,
    required this.secondaryBackground,
    required this.primaryIcon,
    required this.secondaryIcon,
    required this.primarySize,
    required this.secondarySize,
    required this.ringColor,
  });

  final Color primaryBackground;
  final Color secondaryBackground;
  final Color primaryIcon;
  final Color secondaryIcon;
  final double primarySize;
  final double secondarySize;
  final Color ringColor;

  factory TransportControlTheme.standard() {
    return const TransportControlTheme(
      primaryBackground: AppColors.signal,
      secondaryBackground: AppColors.outlineStrong,
      primaryIcon: AppColors.onSignal,
      secondaryIcon: AppColors.textPrimary,
      primarySize: 80,
      secondarySize: 52,
      ringColor: AppColors.signalGlow,
    );
  }

  @override
  TransportControlTheme copyWith({
    Color? primaryBackground,
    Color? secondaryBackground,
    Color? primaryIcon,
    Color? secondaryIcon,
    double? primarySize,
    double? secondarySize,
    Color? ringColor,
  }) {
    return TransportControlTheme(
      primaryBackground: primaryBackground ?? this.primaryBackground,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      primaryIcon: primaryIcon ?? this.primaryIcon,
      secondaryIcon: secondaryIcon ?? this.secondaryIcon,
      primarySize: primarySize ?? this.primarySize,
      secondarySize: secondarySize ?? this.secondarySize,
      ringColor: ringColor ?? this.ringColor,
    );
  }

  @override
  TransportControlTheme lerp(
    ThemeExtension<TransportControlTheme>? other,
    double t,
  ) {
    if (other is! TransportControlTheme) {
      return this;
    }

    return TransportControlTheme(
      primaryBackground:
          Color.lerp(primaryBackground, other.primaryBackground, t) ??
              primaryBackground,
      secondaryBackground:
          Color.lerp(secondaryBackground, other.secondaryBackground, t) ??
              secondaryBackground,
      primaryIcon: Color.lerp(primaryIcon, other.primaryIcon, t) ?? primaryIcon,
      secondaryIcon:
          Color.lerp(secondaryIcon, other.secondaryIcon, t) ?? secondaryIcon,
      primarySize: lerpDouble(primarySize, other.primarySize, t) ?? primarySize,
      secondarySize:
          lerpDouble(secondarySize, other.secondarySize, t) ?? secondarySize,
      ringColor: Color.lerp(ringColor, other.ringColor, t) ?? ringColor,
    );
  }
}

@immutable
class NavigationChromeTheme extends ThemeExtension<NavigationChromeTheme> {
  const NavigationChromeTheme({
    required this.sidebarBackground,
    required this.sidebarBorder,
    required this.itemBackground,
    required this.activeItemBackground,
    required this.activeItemBorder,
    required this.prominentItemBackground,
    required this.prominentItemBorder,
    required this.activeGlow,
    required this.itemRadius,
  });

  final Color sidebarBackground;
  final Color sidebarBorder;
  final Color itemBackground;
  final Color activeItemBackground;
  final Color activeItemBorder;
  final Color prominentItemBackground;
  final Color prominentItemBorder;
  final Color activeGlow;
  final double itemRadius;

  factory NavigationChromeTheme.standard() {
    return const NavigationChromeTheme(
      sidebarBackground: AppColors.surface,
      sidebarBorder: AppColors.outline,
      itemBackground: AppColors.surface,
      activeItemBackground: AppColors.surfaceRaised,
      activeItemBorder: AppColors.signal,
      prominentItemBackground: AppColors.surface,
      prominentItemBorder: AppColors.outline,
      activeGlow: AppColors.signalGlow,
      itemRadius: AppRadii.sm,
    );
  }

  @override
  NavigationChromeTheme copyWith({
    Color? sidebarBackground,
    Color? sidebarBorder,
    Color? itemBackground,
    Color? activeItemBackground,
    Color? activeItemBorder,
    Color? prominentItemBackground,
    Color? prominentItemBorder,
    Color? activeGlow,
    double? itemRadius,
  }) {
    return NavigationChromeTheme(
      sidebarBackground: sidebarBackground ?? this.sidebarBackground,
      sidebarBorder: sidebarBorder ?? this.sidebarBorder,
      itemBackground: itemBackground ?? this.itemBackground,
      activeItemBackground: activeItemBackground ?? this.activeItemBackground,
      activeItemBorder: activeItemBorder ?? this.activeItemBorder,
      prominentItemBackground:
          prominentItemBackground ?? this.prominentItemBackground,
      prominentItemBorder: prominentItemBorder ?? this.prominentItemBorder,
      activeGlow: activeGlow ?? this.activeGlow,
      itemRadius: itemRadius ?? this.itemRadius,
    );
  }

  @override
  NavigationChromeTheme lerp(
    ThemeExtension<NavigationChromeTheme>? other,
    double t,
  ) {
    if (other is! NavigationChromeTheme) {
      return this;
    }

    return NavigationChromeTheme(
      sidebarBackground:
          Color.lerp(sidebarBackground, other.sidebarBackground, t) ??
              sidebarBackground,
      sidebarBorder:
          Color.lerp(sidebarBorder, other.sidebarBorder, t) ?? sidebarBorder,
      itemBackground:
          Color.lerp(itemBackground, other.itemBackground, t) ?? itemBackground,
      activeItemBackground:
          Color.lerp(activeItemBackground, other.activeItemBackground, t) ??
              activeItemBackground,
      activeItemBorder:
          Color.lerp(activeItemBorder, other.activeItemBorder, t) ??
              activeItemBorder,
      prominentItemBackground: Color.lerp(
              prominentItemBackground, other.prominentItemBackground, t) ??
          prominentItemBackground,
      prominentItemBorder:
          Color.lerp(prominentItemBorder, other.prominentItemBorder, t) ??
              prominentItemBorder,
      activeGlow: Color.lerp(activeGlow, other.activeGlow, t) ?? activeGlow,
      itemRadius: lerpDouble(itemRadius, other.itemRadius, t) ?? itemRadius,
    );
  }
}
