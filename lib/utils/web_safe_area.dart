import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'web_safe_area_stub.dart'
    if (dart.library.js_interop) 'web_safe_area_web.dart' as impl;

/// Merges browser-reported CSS safe-area insets (such as the iPhone Home
/// Indicator and Dynamic Island in standalone PWA mode) into [data].
///
/// Uses `max` against existing [MediaQueryData.viewPadding] so Flutter web
/// releases that populate `FlutterView.viewPadding` natively will never
/// double-pad, and subtracts [MediaQueryData.viewInsets] so soft keyboards
/// continue to collapse bottom safe-area padding cleanly.
MediaQueryData mergeWebSafeArea(MediaQueryData data, EdgeInsets webInsets) {
  if (webInsets == EdgeInsets.zero) return data;

  final viewPadding = EdgeInsets.only(
    top: math.max(data.viewPadding.top, webInsets.top),
    right: math.max(data.viewPadding.right, webInsets.right),
    bottom: math.max(data.viewPadding.bottom, webInsets.bottom),
    left: math.max(data.viewPadding.left, webInsets.left),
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

/// Injects CSS `env(safe-area-inset-*)` values into [MediaQuery] on web builds
/// so [SafeArea] and [AppBar] avoid iOS standalone PWA system chrome (Dynamic
/// Island / notch and Home Indicator).
///
/// On non-web platforms this widget is a transparent passthrough unless
/// [insetsOverride] is supplied by a test.
class WebSafeAreaMediaQuery extends StatefulWidget {
  const WebSafeAreaMediaQuery({
    super.key,
    required this.child,
    @visibleForTesting this.insetsOverride,
  });

  final Widget child;
  final ValueListenable<EdgeInsets>? insetsOverride;

  @override
  State<WebSafeAreaMediaQuery> createState() => _WebSafeAreaMediaQueryState();
}

class _WebSafeAreaMediaQueryState extends State<WebSafeAreaMediaQuery> {
  EdgeInsets _insets = EdgeInsets.zero;
  VoidCallback? _unsubscribe;

  @override
  void initState() {
    super.initState();
    _attachSource();
  }

  @override
  void didUpdateWidget(WebSafeAreaMediaQuery oldWidget) {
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
    if (!kIsWeb) return;
    _insets = impl.readWebSafeAreaInsets();
    _unsubscribe = impl.subscribeWebSafeAreaChanges(_onWebInsetsChanged);
  }

  void _detachSource(ValueListenable<EdgeInsets>? override) {
    override?.removeListener(_onOverrideChanged);
    _unsubscribe?.call();
    _unsubscribe = null;
  }

  void _onOverrideChanged() {
    final next = widget.insetsOverride?.value ?? EdgeInsets.zero;
    if (next == _insets || !mounted) return;
    setState(() => _insets = next);
  }

  void _onWebInsetsChanged(EdgeInsets next) {
    if (next == _insets || !mounted) return;
    setState(() => _insets = next);
  }

  @override
  Widget build(BuildContext context) {
    if (_insets == EdgeInsets.zero) {
      return widget.child;
    }
    final mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: mergeWebSafeArea(mediaQuery, _insets),
      child: widget.child,
    );
  }
}
