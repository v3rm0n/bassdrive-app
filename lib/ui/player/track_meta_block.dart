import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';
import 'player_layout_scale.dart';

class TrackMetaBlock extends StatelessWidget {
  const TrackMetaBlock({
    super.key,
    required this.title,
    required this.subtitle,
    required this.scale,
    this.detail,
    this.align = TextAlign.center,
    this.onSubtitleTap,
  });

  final String title;
  final String subtitle;
  final String? detail;
  final PlayerLayoutScale scale;
  final TextAlign align;
  final VoidCallback? onSubtitleTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final crossAxis = align == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final subtitleText = Text(
      subtitle,
      style: theme.textTheme.titleLarge?.copyWith(
        color: AppColors.signal,
        fontWeight: FontWeight.w600,
      ),
      textAlign: align,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    return Column(
      crossAxisAlignment: crossAxis,
      children: [
        Text(
          title,
          style: AppTypography.display(
            size: scale.titleSize,
            weight: FontWeight.w800,
            height: 0.94,
          ),
          textAlign: align,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        SizedBox(height: scale.metaSpacing),
        if (onSubtitleTap == null)
          subtitleText
        else
          Tooltip(
            message: 'Open show archive',
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: onSubtitleTap,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                hoverColor: AppColors.signalSurface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: subtitleText),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.signal,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (detail != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: AppColors.outline),
            ),
            child: Text(
              detail!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: align,
            ),
          ),
        ],
      ],
    );
  }
}
