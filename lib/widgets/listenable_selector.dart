import 'package:flutter/widgets.dart';

/// Rebuilds only when the part of a listenable used by this widget changes.
/// Select an immutable value (such as a record) that supports equality.
class ListenableSelector<T> extends StatefulWidget {
  const ListenableSelector({
    super.key,
    required this.listenable,
    required this.select,
    required this.builder,
  });

  final Listenable listenable;
  final T Function() select;
  final Widget Function(BuildContext, T) builder;

  @override
  State<ListenableSelector<T>> createState() => _ListenableSelectorState<T>();
}

class _ListenableSelectorState<T> extends State<ListenableSelector<T>> {
  late T _value;

  @override
  void initState() {
    super.initState();
    _value = widget.select();
    widget.listenable.addListener(_update);
  }

  @override
  void didUpdateWidget(ListenableSelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.listenable != oldWidget.listenable) {
      oldWidget.listenable.removeListener(_update);
      widget.listenable.addListener(_update);
    }
    _value = widget.select();
  }

  void _update() {
    final next = widget.select();
    if (next != _value) setState(() => _value = next);
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}
