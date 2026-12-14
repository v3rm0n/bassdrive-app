import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'web_safe_area_stub.dart'
    if (dart.library.js_interop) 'web_safe_area_web.dart' as impl;

/// Merge platform insets without double-counting native padding or covering
/// space already occupied by the keyboard.
MediaQueryData mergeAppSafeArea(MediaQueryData data, EdgeInsets extraInsets) {
  if (extraInsets == EdgeInsets.zero) return data;

  final viewPadding = EdgeInsets.only(
    top: math.max(data.viewPadding.top, extraInsets.top),
    right: math.max(data.viewPadding.right, extraInsets.right),
    bottom: math.max(data.viewPadding.bottom, extraInsets.bottom),
    left: math.max(data.viewPadding.left, extraInsets.left),
  );
  final padding = EdgeInsets.only(
    top: math.max(0.0, viewPadding.top - data.viewInsets.top),
    right: math.max(0.0, viewPadding.right - data.viewInsets.right),
    bottom: math.max(0.0, viewPadding.bottom - data.viewInsets.bottom),
    left: math.max(0.0, viewPadding.left - data.viewInsets.left),
  );

  return data.copyWith(
    padding: padding,
    viewPadding: viewPadding,
  );
}

/// Exposes browser CSS safe areas and the transparent macOS title bar to
/// SafeArea and AppBar while allowing backgrounds to fill the window.
class AppSafeAreaMediaQuery extends StatefulWidget {
  const AppSafeAreaMediaQuery({
    super.key,
    required this.child,
    @visibleForTesting this.insetsOverride,
  });

  final Widget child;
  final ValueListenable<EdgeInsets>? insetsOverride;

  @override
  State<AppSafeAreaMediaQuery> createState() => _AppSafeAreaMediaQueryState();
}

class _AppSafeAreaMediaQueryState extends State<AppSafeAreaMediaQuery> {
  EdgeInsets _insets = EdgeInsets.zero;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _attachSource();
  }

  @override
  void didUpdateWidget(AppSafeAreaMediaQuery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.insetsOverride != widget.insetsOverride) {
      _detachSource(oldWidget.insetsOverride);
      _attachSource();
    }
  }

  @override
  void dispose() {
    _detachSource(widget.insetsOverride);
    super.dispose();
  }

  void _attachSource() {
    final override = widget.insetsOverride;
    if (override != null) {
      _insets = override.value;
      override.addListener(_onOverrideChanged);
      return;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      const channel = EventChannel('io.maido.bassdrive/titleBarInset');
      final subscription = channel.receiveBroadcastStream().listen((height) {
        _onInsetsChanged(EdgeInsets.only(top: height as double));
      });
      _unsubscribe = subscription.cancel;
      return;
    }
    if (!kIsWeb) return;
    _insets = impl.readWebSafeAreaInsets();
    _unsubscribe = impl.subscribeWebSafeAreaChanges(_onInsetsChanged);
  }

  void _detachSource(ValueListenable<EdgeInsets>? override) {
    override?.removeListener(_onOverrideChanged);
    _unsubscribe?.call();
    _unsubscribe = null;
  }

  void _onOverrideChanged() {
    _onInsetsChanged(widget.insetsOverride?.value ?? EdgeInsets.zero);
  }

  void _onInsetsChanged(EdgeInsets next) {
    if (next == _insets || !mounted) return;
    setState(() => _insets = next);
  }

  @override
  Widget build(BuildContext context) {
    // Keep the navigator mounted when the title bar disappears in full screen.
    final mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: mergeAppSafeArea(mediaQuery, _insets),
      child: widget.child,
    );
  }
}
