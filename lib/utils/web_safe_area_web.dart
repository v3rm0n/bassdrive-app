import 'dart:js_interop';

import 'package:flutter/widgets.dart';

@JS('__bassdriveGetSafeArea')
external JSString? _getSafeAreaString();

@JS('window.addEventListener')
external void _addWindowEventListener(String type, JSFunction listener);

@JS('window.removeEventListener')
external void _removeWindowEventListener(String type, JSFunction listener);

EdgeInsets readWebSafeAreaInsets() {
  try {
    final raw = _getSafeAreaString()?.toDart;
    if (raw == null || raw.isEmpty) return EdgeInsets.zero;
    final parts = raw.split(',');
    if (parts.length != 4) return EdgeInsets.zero;
    return EdgeInsets.only(
      top: _parseInset(parts[0]),
      right: _parseInset(parts[1]),
      bottom: _parseInset(parts[2]),
      left: _parseInset(parts[3]),
    );
  } catch (_) {
    return EdgeInsets.zero;
  }
}

double _parseInset(String value) {
  final parsed = double.tryParse(value);
  if (parsed == null || !parsed.isFinite || parsed <= 0) {
    return 0;
  }
  return parsed;
}

VoidCallback subscribeWebSafeAreaChanges(
  void Function(EdgeInsets insets) onChange,
) {
  final listener = ((JSAny? _) {
    onChange(readWebSafeAreaInsets());
  }).toJS;

  _addWindowEventListener('bassdrive-safe-area-change', listener);
  return () {
    _removeWindowEventListener('bassdrive-safe-area-change', listener);
  };
}
