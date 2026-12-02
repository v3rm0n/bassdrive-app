import 'package:flutter/widgets.dart';

EdgeInsets readWebSafeAreaInsets() => EdgeInsets.zero;

VoidCallback subscribeWebSafeAreaChanges(
  void Function(EdgeInsets insets) onChange,
) {
  return () {};
}
