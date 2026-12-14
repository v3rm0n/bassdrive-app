import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';
import '../theme/interaction.dart';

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
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(color: AppColors.signal));
    return LayoutBuilder(builder: (context, constraints) {
      final size = (constraints.maxWidth * .143).clamp(34.0, 58.0);
      final stacked = constraints.maxWidth < 274 ||
          MediaQuery.textScalerOf(context).scale(16) > 22;
      final heading = LayoutBuilder(builder: (context, space) {
        final text = title.toUpperCase();
        final style = AppTypography.display(
            size: size, weight: FontWeight.w900, height: 1);
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 2,
        );
        // Aim for two lines without breaking a word beside the play button.
        // At the minimum size let the heading grow instead of losing text.
        bool fits(double fontSize) {
          painter.text =
              TextSpan(text: text, style: style.copyWith(fontSize: fontSize));
          painter.layout(maxWidth: space.maxWidth);
          return !painter.didExceedMaxLines &&
              painter.minIntrinsicWidth <= space.maxWidth;
        }

        var fitted = fits(size) ? size : 24.0;
        var upper = size;
        while (upper - fitted > 1) {
          final middle = (fitted + upper) / 2;
          if (fits(middle)) {
            fitted = middle;
          } else {
            upper = middle;
          }
        }
        painter.dispose();
        return Text(text,
            semanticsLabel: title, style: style.copyWith(fontSize: fitted));
      });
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
              child: AppInkWell(
                onTap: onSubtitleTap,
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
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
