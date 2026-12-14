import 'package:flutter/material.dart';

import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/component_theme_extensions.dart';
import '../ui/theme/interaction.dart';

class AppTheme {
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      primary: AppColors.signal,
      onPrimary: AppColors.onSignal,
      primaryContainer: AppColors.surfaceRaised,
      onPrimaryContainer: AppColors.signal,
      secondary: AppColors.signal,
      onSecondary: AppColors.onSignal,
      secondaryContainer: AppColors.surfaceOverlay,
      onSecondaryContainer: AppColors.textPrimary,
      tertiary: AppColors.onAir,
      onTertiary: AppColors.textPrimary,
      tertiaryContainer: AppColors.onAirSurface,
      onTertiaryContainer: AppColors.onAir,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      surfaceContainerLowest: AppColors.backgroundDeep,
      surfaceContainerLow: AppColors.background,
      surfaceContainer: AppColors.surface,
      surfaceContainerHigh: AppColors.surfaceRaised,
      surfaceContainerHighest: AppColors.surfaceOverlay,
      outline: AppColors.outlineStrong,
      outlineVariant: AppColors.outline,
      error: AppColors.error,
      onError: AppColors.onSignal,
    );
    final textTheme = AppTypography.textTheme(colorScheme);
    final squareish = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
    );

    const menuPadding = EdgeInsets.all(5);
    const menuShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.control + 5)),
      side: BorderSide(color: AppColors.outlineStrong),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.surfaceRaised,
      primaryColor: AppColors.signal,
      colorScheme: colorScheme,
      textTheme: textTheme,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      focusColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: AppColors.hover,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpacing.md,
        titleTextStyle: textTheme.displaySmall,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: AppElevation.card,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: const BorderSide(color: AppColors.outline),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
          style: InteractionLayer.buttonStyle(const CircleBorder())),
      switchTheme:
          const SwitchThemeData(overlayColor: InteractionLayer.transparent),
      listTileTheme: ListTileThemeData(
        shape: InteractionLayer.row,
        iconColor: AppColors.textSecondary,
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodySmall,
        selectedColor: AppColors.signal,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.textPrimary,
        unselectedLabelColor: AppColors.textMuted,
        labelStyle: textTheme.headlineSmall,
        unselectedLabelStyle: textTheme.headlineSmall,
        indicatorColor: AppColors.signal,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderRadius: BorderRadius.circular(AppRadii.xs),
          borderSide: const BorderSide(color: AppColors.signal, width: 3),
        ),
        dividerColor: AppColors.outline,
        labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        splashBorderRadius: BorderRadius.circular(AppRadii.control),
        overlayColor: InteractionLayer.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hoverColor: AppColors.hover,
        filled: true,
        fillColor: AppColors.surface,
        hintStyle: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
        prefixIconColor: AppColors.textMuted,
        suffixIconColor: AppColors.textMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: const BorderSide(color: AppColors.signal, width: 2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.signalSurface,
        deleteIconColor: AppColors.textSecondary,
        side: const BorderSide(color: AppColors.outline),
        labelStyle: textTheme.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.backgroundDeep,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        height: 74,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? AppColors.signal : AppColors.textMuted,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
          );
        }),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.outline,
        thickness: 1,
        space: 1,
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: AppColors.signal,
        inactiveTrackColor: AppColors.outline,
        thumbColor: AppColors.signal,
        overlayColor: Colors.transparent,
        trackHeight: 4,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.signal,
        linearTrackColor: AppColors.outline,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: InteractionLayer.buttonStyle(squareish, onSignal: true)
            .merge(ElevatedButton.styleFrom(
          foregroundColor: AppColors.onSignal,
          backgroundColor: AppColors.signal,
          elevation: 0,
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          textStyle: textTheme.labelLarge,
        )),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: InteractionLayer.buttonStyle(squareish, onSignal: true)
            .merge(FilledButton.styleFrom(
          foregroundColor: AppColors.onSignal,
          backgroundColor: AppColors.signal,
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          textStyle: textTheme.labelLarge,
        )),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: InteractionLayer.buttonStyle(squareish)
            .merge(OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.outlineStrong),
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          textStyle: textTheme.labelLarge,
        )),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            InteractionLayer.buttonStyle(squareish).merge(TextButton.styleFrom(
          foregroundColor: AppColors.signal,
          textStyle: textTheme.labelLarge,
        )),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: const BorderSide(color: AppColors.outlineStrong),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceOverlay,
        contentTextStyle:
            textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
        actionTextColor: AppColors.signal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: const BorderSide(color: AppColors.outlineStrong),
        ),
      ),
      menuTheme: const MenuThemeData(
          style: MenuStyle(
        padding: WidgetStatePropertyAll(menuPadding),
        shape: WidgetStatePropertyAll(menuShape),
        backgroundColor: WidgetStatePropertyAll(AppColors.surfaceRaised),
        surfaceTintColor: InteractionLayer.transparent,
      )),
      popupMenuTheme: PopupMenuThemeData(
        menuPadding: menuPadding,
        color: AppColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        textStyle: textTheme.bodyLarge,
        shape: menuShape,
      ),
      iconTheme: const IconThemeData(color: AppColors.textSecondary),
      extensions: <ThemeExtension<dynamic>>[
        TransportControlTheme.standard(),
        NavigationChromeTheme.standard(),
      ],
    );
  }
}
