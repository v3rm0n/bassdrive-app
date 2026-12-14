import 'package:flutter/material.dart';

import 'app_theme_tokens.dart';

/// Paint one state at a time behind the content. In particular, pressing a
/// hovered control replaces its tint instead of stacking two ink highlights.
class InteractionLayer extends StatefulWidget {
  const InteractionLayer({
    super.key,
    this.states,
    this.focused = false,
    required this.child,
    this.shape = row,
    this.onSignal = false,
    this.inset = EdgeInsets.zero,
  });

  static const row = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.control)));
  static const transparent = WidgetStatePropertyAll(Colors.transparent);

  /// Buttons supply their own states. For controls without a states controller
  /// (such as sliders), observe the pointer without entering the gesture arena.
  final Set<WidgetState>? states;

  /// Used when the focus node belongs to a parent, as in a TabBar.
  final bool focused;
  final Widget child;
  final OutlinedBorder shape;
  final bool onSignal;
  final EdgeInsets inset;

  static Color tint(Set<WidgetState> states) {
    if (states.contains(WidgetState.disabled)) return Colors.transparent;
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.dragged)) {
      return AppColors.pressed;
    }
    if (states.contains(WidgetState.hovered)) return AppColors.hover;
    return Colors.transparent;
  }

  static ButtonStyle buttonStyle(OutlinedBorder shape,
          {bool onSignal = false}) =>
      ButtonStyle(
        overlayColor: transparent,
        splashFactory: NoSplash.splashFactory,
        shape: WidgetStatePropertyAll(shape),
        backgroundBuilder: (context, states, child) => InteractionLayer(
          shape: shape,
          states: states,
          onSignal: onSignal,
          child: child!,
        ),
      );

  @override
  State<InteractionLayer> createState() => _InteractionLayerState();
}

class _InteractionLayerState extends State<InteractionLayer> {
  bool _overChild = false;
  final _observed = <WidgetState>{};

  void _update(WidgetState state, bool active) {
    if (widget.states != null || _observed.contains(state) == active) return;
    setState(() {
      if (active) {
        _observed.add(state);
      } else {
        _observed.remove(state);
      }
    });
  }

  // MouseRegion also enters ancestor rows when pointing at a trailing action.
  // Limit the highlight to the innermost control.
  void _notifyParent(bool inside) {
    final parent = context.findAncestorStateOfType<_InteractionLayerState>();
    if (parent != null && parent._overChild != inside) {
      parent.setState(() => parent._overChild = inside);
    }
  }

  @override
  Widget build(BuildContext context) {
    final states = widget.states ?? _observed;
    final shape = widget.shape;
    final inset = widget.inset;
    final onSignal = widget.onSignal;
    final focused = widget.focused ||
        states.contains(WidgetState.focused) &&
            !states.contains(WidgetState.disabled) &&
            (widget.states == null || Focus.of(context).hasPrimaryFocus);
    final color =
        _overChild ? Colors.transparent : InteractionLayer.tint(states);
    final layer = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppMotion.quick,
      curve: AppMotion.entranceCurve,
      decoration: ShapeDecoration(
        shape: shape,
        color: onSignal && color == AppColors.pressed
            ? AppColors.onSignal.withValues(alpha: .14)
            : color,
      ),
      foregroundDecoration: ShapeDecoration(
        shape: shape.copyWith(
          side: BorderSide(
            color: !focused
                ? Colors.transparent
                : onSignal
                    ? AppColors.onSignal
                    : AppColors.signal,
            width: 2,
          ),
        ),
      ),
      child: inset == EdgeInsets.zero ? widget.child : null,
    );
    // Preserve the full tap target and the alignment of the content.
    Widget content = inset == EdgeInsets.zero
        ? layer
        : Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: Padding(padding: inset, child: layer)),
            widget.child,
          ]);
    if (widget.states == null) {
      content = Focus(
        canRequestFocus: false,
        onFocusChange: (value) => _update(WidgetState.focused, value),
        child: Listener(
          onPointerDown: (_) => _update(WidgetState.pressed, true),
          onPointerUp: (_) => _update(WidgetState.pressed, false),
          onPointerCancel: (_) => _update(WidgetState.pressed, false),
          child: content,
        ),
      );
    }
    return MouseRegion(
      onEnter: (_) {
        _notifyParent(true);
        _update(WidgetState.hovered, true);
      },
      onExit: (_) {
        _notifyParent(false);
        _update(WidgetState.hovered, false);
        if (_overChild) setState(() => _overChild = false);
      },
      child: content,
    );
  }
}

/// Keep Flutter's gesture arena, semantics and focus traversal. Only replace
/// the ink painting, so a moving list item always owns its highlight.
class AppInkWell extends StatefulWidget {
  const AppInkWell({
    super.key,
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.shape = InteractionLayer.row,
    this.inset = EdgeInsets.zero,
    this.onSignal = false,
  });

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final OutlinedBorder shape;
  final EdgeInsets inset;
  final bool onSignal;

  @override
  State<AppInkWell> createState() => _AppInkWellState();
}

class _AppInkWellState extends State<AppInkWell> {
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InkWell(
        statesController: _states,
        overlayColor: InteractionLayer.transparent,
        splashFactory: NoSplash.splashFactory,
        customBorder: widget.shape,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: ValueListenableBuilder(
          valueListenable: _states,
          builder: (context, states, child) => InteractionLayer(
            states: states,
            shape: widget.shape,
            onSignal: widget.onSignal,
            inset: widget.inset,
            child: child!,
          ),
          child: widget.child,
        ),
      );
}
