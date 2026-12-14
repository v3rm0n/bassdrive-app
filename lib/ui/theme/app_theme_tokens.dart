import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shortwave uses warm charcoal, paper white and a yellow transport.
class AppColors {
  static const Color signal = Color(0xFFFFCE48);
  static const Color signalPressed = Color(0xFFE6BC2E);
  static const Color signalGlow = Color(0x40FFCE48);
  static const Color signalSurface = Color(0x1FFFCE48);
  static const Color onSignal = Color(0xFF1A1405);

  static const Color onAir = Color(0xFFFF654E);
  static const Color onAirGlow = Color(0x40FF654E);
  static const Color onAirSurface = Color(0x22FF654E);

  static const Color backgroundDeep = Color(0xFF121110);
  static const Color background = Color(0xFF151413);
  static const Color surface = Color(0xFF242321);
  static const Color surfaceRaised = Color(0xFF302E2B);
  static const Color surfaceOverlay = Color(0xFF3D3935);

  static const Color textPrimary = Color(0xFFFFF9ED);
  static const Color hover = Color(0x14FFF9ED); // Paper white at 8%.
  static const Color pressed = Color(0x24FFF9ED); // Paper white at 14%.
  static const Color textSecondary = Color(0xFFC4BFB7);
  static const Color textMuted = Color(0xFFA9A49D);

  static const Color outline = Color(0xFF383532);
  static const Color outlineStrong = Color(0xFF514D47);
  static const Color success = Color(0xFF8FD9A8);
  static const Color error = Color(0xFFFF7A7A);
}

class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 40;
}

/// Radii follow hierarchy: small tiles are nearly square, sheets are softer,
/// and only the transport buttons are fully round.
class AppRadii {
  static const double xs = 2;
  static const double sm = 6;
  static const double control = 8;
  static const double md = 10;
  static const double lg = 16;
  static const double xl = 22;
  static const double pill = 999;
}

class AppElevation {
  static const double card = 0;
  static const double floating = 0;
  static const double focused = 6;
}

class AppMotion {
  static const Duration quick = Duration(milliseconds: 140);
  static const Duration regular = Duration(milliseconds: 260);
  static const Duration emphasis = Duration(milliseconds: 420);

  /// One beat at 174 BPM, the drum & bass reference tempo.
  static const Duration beat = Duration(microseconds: 344828);

  static const Curve entranceCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;
  static const Curve pulseCurve = Curves.easeInOut;
}

class AppTypography {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextStyle display({
    required double size,
    FontWeight weight = FontWeight.w800,
    Color color = AppColors.textPrimary,
    double height = 0.95,
    double letterSpacing = 0,
  }) {
    return GoogleFonts.bigShoulders(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  static TextStyle kicker({
    double size = 11,
    Color color = AppColors.textMuted,
    double letterSpacing = 1.4,
  }) {
    return GoogleFonts.instrumentSans(
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1.2,
      letterSpacing: letterSpacing,
      color: color,
      fontFeatures: tabular,
    );
  }

  static TextStyle _ui(
    double size,
    FontWeight weight,
    Color color, {
    double height = 1.4,
    double letterSpacing = 0,
  }) {
    return GoogleFonts.instrumentSans(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  static TextTheme textTheme(ColorScheme colorScheme) {
    final onSurface = colorScheme.onSurface;
    // Touch all 7 bundled font weights so offline/test font loading warms every asset.
    display(size: 64, weight: FontWeight.w900, color: onSurface);
    _ui(12, FontWeight.w700, onSurface);

    return TextTheme(
      displayLarge:
          display(size: 56, weight: FontWeight.w900, color: onSurface),
      displayMedium:
          display(size: 40, weight: FontWeight.w800, color: onSurface),
      displaySmall: display(
        size: 32,
        weight: FontWeight.w800,
        color: onSurface,
        height: 1.0,
      ),
      headlineMedium:
          display(size: 28, weight: FontWeight.w700, color: onSurface),
      headlineSmall:
          display(size: 24, weight: FontWeight.w700, color: onSurface),
      titleLarge: _ui(17, FontWeight.w600, onSurface, height: 1.3),
      titleMedium: _ui(15, FontWeight.w600, onSurface, height: 1.3),
      titleSmall: _ui(13, FontWeight.w600, onSurface, height: 1.3),
      bodyLarge: _ui(16, FontWeight.w400, onSurface, height: 1.45),
      bodyMedium:
          _ui(14, FontWeight.w400, AppColors.textSecondary, height: 1.4),
      bodySmall: _ui(12.5, FontWeight.w400, AppColors.textMuted, height: 1.35),
      labelLarge: _ui(15, FontWeight.w600, onSurface, height: 1.2),
      labelMedium:
          _ui(13, FontWeight.w500, AppColors.textSecondary, height: 1.2)
              .copyWith(fontFeatures: tabular),
      labelSmall: _ui(11.5, FontWeight.w500, AppColors.textMuted, height: 1.2)
          .copyWith(fontFeatures: tabular),
    );
  }
}
