import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';

class TrackMetaBlock extends StatelessWidget {
  const TrackMetaBlock({
    super.key,
    required this.title,
    required this.subtitle,
    this.detail,
    this.transport,
    this.onSubtitleTap,
  });

  final String title;
  final String subtitle;
  final String? detail;
  final Widget? transport;
  final VoidCallback? onSubtitleTap;

  @override
  Widget build(BuildContext context) {
    final byline = Text(subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(color: AppColors.signal));
    return LayoutBuilder(builder: (context, constraints) {
      final size = (constraints.maxWidth * .143).clamp(34.0, 58.0);
      final stacked = constraints.maxWidth < 274 ||
          MediaQuery.textScalerOf(context).scale(16) > 22;
      final heading = Text(title.toUpperCase(),
          semanticsLabel: title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.display(
              size: size, weight: FontWeight.w900, height: 1));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (detail != null) ...[
          Text(detail!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.kicker(color: AppColors.signal)),
          const SizedBox(height: 10),
        ],
        if (transport == null || stacked)
          heading
        else
          Row(children: [
            Expanded(child: heading),
            const SizedBox(width: 10),
            transport!
          ]),
        const SizedBox(height: 8),
        if (onSubtitleTap == null)
          byline
        else
          Tooltip(
              message: 'Open show archive',
              child: InkWell(
                onTap: onSubtitleTap,
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: byline),
                      const Icon(Icons.chevron_right_rounded,
                          color: AppColors.signal, size: 18),
                    ])),
              )),
        if (stacked && transport != null) Center(child: transport),
      ]);
    });
  }
}
