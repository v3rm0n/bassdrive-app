import 'package:flutter/foundation.dart';

import 'platform_info.dart';

class PlatformUtils {
  /// Forces the desktop or mobile layout, for tests and screenshots.
  @visibleForTesting
  static bool? debugIsDesktopOverride;

  static bool get isWeb => kIsWeb;

  static bool get isDesktop {
    final override = debugIsDesktopOverride;
    if (override != null) return override;
    if (kIsWeb) return false;
    return platformIsMacOS || platformIsWindows || platformIsLinux;
  }

  /// Whether software volume controls should be shown.
  ///
  /// Mobile browsers (especially iOS Safari/PWA, where HTMLMediaElement.volume
  /// is read-only) rely on hardware volume buttons just like native mobile apps.
  static bool get supportsVolumeControl {
    final override = debugIsDesktopOverride;
    if (override != null) return override;
    if (kIsWeb) {
      return defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android;
    }
    return isDesktop;
  }
}
