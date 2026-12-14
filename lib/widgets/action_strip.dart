import 'package:flutter/material.dart';

import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';

/// Related commands share one surface. Compact rows also accept native
/// controls such as PopupMenuButton so they retain their keyboard behaviour.
class ActionStrip extends StatelessWidget {
  const ActionStrip({super.key, required this.children, this.raised = false})
      : compact = false,
        _dialog = false;

  /// AlertDialog measures intrinsic sizes, so it cannot use LayoutBuilder.
  const ActionStrip.dialog({super.key, required this.children})
      : compact = false,
        raised = false,
        _dialog = true;

  const ActionStrip.compact(
      {super.key, required this.children, this.raised = false})
      : compact = true,
        _dialog = false;

  final List<Widget> children;
  final bool compact;
  final bool raised;
  final bool _dialog;

  @override
  Widget build(BuildContext context) {
    final surface = raised ? AppColors.surfaceRaised : AppColors.surface;
    if (compact) {
      return _StripLayout(
        compact: true,
        stacked: false,
        child: _surface(
            surface,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0) _divider(),
                  SizedBox.square(
                      dimension: kMinInteractiveDimension, child: child),
                ],
              ],
            )),
      );
    }
    if (_dialog) {
      // Allow for the dialog inset (40) and action padding (24) on each side.
      final width = (MediaQuery.sizeOf(context).width - 128).clamp(0.0, 360.0);
      return SizedBox(width: width, child: _actions(context, width, surface));
    }
    return LayoutBuilder(
        builder: (context, bounds) =>
            _actions(context, bounds.maxWidth, surface));
  }

  Widget _actions(BuildContext context, double width, Color surface) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cell = width / children.length / scale;
    // Keep labels visible as the available space per action shrinks.
    final vertical = children.length > 1 && cell < 88;
    final stacked = !vertical && cell < 128;
    final items = <Widget>[
      for (final (index, child) in children.indexed) ...[
        if (index > 0)
          if (vertical)
            const Divider(
                indent: 12, endIndent: 12, color: AppColors.outlineStrong)
          else
            Center(child: _divider(stacked: stacked)),
        if (vertical) child else Expanded(child: child),
      ],
    ];
    final group = vertical
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: items)
        : IntrinsicHeight(
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items));
    return _StripLayout(
        compact: false, stacked: stacked, child: _surface(surface, group));
  }

  Widget _divider({bool stacked = false}) => Container(
      width: 1, height: stacked ? 28 : 20, color: AppColors.outlineStrong);

  static Widget _surface(Color color, Widget child) => Material(
        color: color,
        borderRadius: BorderRadius.circular(AppRadii.md),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}

class _StripLayout extends InheritedWidget {
  const _StripLayout(
      {required this.compact, required this.stacked, required super.child});
  final bool compact;
  final bool stacked;

  @override
  bool updateShouldNotify(_StripLayout oldWidget) =>
      compact != oldWidget.compact || stacked != oldWidget.stacked;
}

/// A single action also works outside a strip, for standalone commands.
class StripAction extends StatelessWidget {
  const StripAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tooltip,
    this.semanticsLabel,
    this.color,
    this.count,
    this.selected,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final String? tooltip;
  final String? semanticsLabel;
  final Color? color;
  final int? count;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final layout = context.dependOnInheritedWidgetOfExactType<_StripLayout>();
    final compact = layout?.compact ?? false;
    final stacked = layout?.stacked == true && icon != null;
    final foreground = color ??
        (selected == true
            ? AppColors.signal
            : onPressed == null
                ? AppColors.textMuted
                : AppColors.textPrimary);
    final text = Text(label,
        semanticsLabel: semanticsLabel,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: foreground,
              fontSize: stacked ? 12 : 14,
              fontWeight: FontWeight.w600,
              fontFeatures: AppTypography.tabular,
            ));
    final showCount = (count ?? 0) > 0;
    Widget number() => Text('$count',
        style: AppTypography.display(size: 18, color: AppColors.signal));
    final content = compact
        ? icon ?? text
        : stacked
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  icon!,
                  if (showCount) ...[const SizedBox(width: 6), number()],
                ]),
                const SizedBox(height: 4),
                text,
              ])
            : Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                    if (icon != null) ...[icon!, const SizedBox(width: 8)],
                    Flexible(child: text),
                    if (showCount) ...[const SizedBox(width: 6), number()],
                  ]);
    final button = Semantics(
      button: true,
      enabled: onPressed != null,
      label: compact ? tooltip ?? label : null,
      selected: selected,
      child: AppInkWell(
        onTap: onPressed,
        shape: compact ? const CircleBorder() : InteractionLayer.row,
        inset: EdgeInsets.all(compact ? 4 : 2),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: stacked ? 62 : kMinInteractiveDimension,
              minWidth: kMinInteractiveDimension),
          child: Padding(
            padding: compact
                ? EdgeInsets.zero
                : EdgeInsets.symmetric(
                    horizontal: layout == null ? 12 : 5, vertical: 8),
            child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: IconTheme.merge(
                  data: IconThemeData(size: 20, color: foreground),
                  child: content,
                )),
          ),
        ),
      ),
    );
    final message = tooltip ?? (compact ? label : null);
    final control = message == null
        ? button
        : Tooltip(
            message: message,
            excludeFromSemantics: compact || message == label,
            child: button);
    return layout == null
        ? ActionStrip._surface(AppColors.surface, control)
        : control;
  }
}

/// Shared confirmation layout for destructive settings and download actions.
class ConfirmActions extends StatelessWidget {
  const ConfirmActions(
      {super.key, required this.label, this.icon = Icons.delete_outline});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ActionStrip.dialog(children: [
        StripAction(
            label: 'Cancel',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context, false)),
        StripAction(
            label: label,
            icon: Icon(icon),
            color: AppColors.error,
            onPressed: () => Navigator.pop(context, true)),
      ]);
}
