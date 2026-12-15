import 'package:flutter/material.dart';

import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';

/// Leave the full row tappable, with breathing room between highlights.
class InteractiveTile extends StatelessWidget {
  const InteractiveTile({
    super.key,
    required this.title,
    required this.onTap,
    this.leading,
    this.trailing,
    this.subtitle,
    this.iconColor,
    this.textColor,
  });

  final Widget title;
  final Widget? leading;
  final Widget? trailing;
  final Widget? subtitle;
  final Color? iconColor;
  final Color? textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppInkWell(
        onTap: onTap,
        inset: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: ListTile(
          leading: leading,
          title: title,
          subtitle: subtitle,
          trailing: trailing,
          iconColor: iconColor,
          textColor: textColor,
        ),
      );
}

/// Keep the native menu route, selection, and keyboard navigation. Standard
/// PopupMenuItem paints a square InkWell all the way to the menu edges.
class AppMenuItem<T> extends PopupMenuItem<T> {
  const AppMenuItem(
      {super.key,
      super.value,
      super.onTap,
      super.enabled,
      required super.child});

  @override
  PopupMenuItemState<T, AppMenuItem<T>> createState() => _AppMenuItemState<T>();
}

class _AppMenuItemState<T> extends PopupMenuItemState<T, AppMenuItem<T>> {
  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: buildSemantics(
          child: AppInkWell(
            onTap: widget.enabled ? handleTap : null,
            inset: const EdgeInsets.symmetric(vertical: 1),
            child: Container(
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              constraints: BoxConstraints(minHeight: widget.height),
              child: DefaultTextStyle(
                style: Theme.of(context).textTheme.titleMedium!,
                child: widget.child!,
              ),
            ),
          ),
        ),
      );
}
