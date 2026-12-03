import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/show.dart';
import '../ui/theme/app_theme_tokens.dart';

class ShowListItem extends StatelessWidget {
  final Show show;
  final VoidCallback onTap;
  final String? dayLabel;
  final bool isFollowed;
  final VoidCallback? onToggleFollow;

  const ShowListItem({
    super.key,
    required this.show,
    required this.onTap,
    this.dayLabel,
    this.isFollowed = false,
    this.onToggleFollow,
  });

  static String? _shortDate(Episode? episode) {
    final date = episode?.date;
    if (date == null) return episode?.dateLabel;
    final month = Episode.monthNames[date.month - 1].substring(0, 3);
    return '${date.day} $month ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = show.episodes.length;
    final latest =
        show.episodes.isEmpty ? null : _shortDate(show.episodes.first);
    final countLabel = '$count ${count == 1 ? 'episode' : 'episodes'}';

    final metaParts = [
      countLabel,
      if (latest != null) 'Latest $latest',
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            12,
            AppSpacing.sm,
            12,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.outline)),
          ),
          child: Row(
            children: [
              ShowMonogram(name: show.name, size: 52),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      show.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (dayLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.signalSurface,
                              borderRadius: BorderRadius.circular(AppRadii.xs),
                              border: Border.all(
                                color: AppColors.signal.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              dayLabel!.toUpperCase(),
                              style: AppTypography.kicker(
                                size: 9.5,
                                color: AppColors.signal,
                              ),
                            ),
                          ),
                        Text(
                          metaParts.join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              if (onToggleFollow != null) ...[
                FollowShowButton(
                  isFollowed: isFollowed,
                  onPressed: onToggleFollow!,
                ),
                const SizedBox(width: AppSpacing.xxs),
              ],
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Explicit follow toggle for shows, distinct from the heart used to favourite
/// individual episodes.
class FollowShowButton extends StatelessWidget {
  const FollowShowButton({
    super.key,
    required this.isFollowed,
    required this.onPressed,
  });

  final bool isFollowed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final foreground =
        isFollowed ? AppColors.signal : AppColors.textSecondary;

    return Tooltip(
      message: isFollowed ? 'Unfollow show' : 'Follow show',
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(
          isFollowed ? Icons.check_rounded : Icons.add_rounded,
          size: 15,
        ),
        label: Text(isFollowed ? 'Following' : 'Follow'),
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          backgroundColor:
              isFollowed ? AppColors.signalSurface : AppColors.surface,
          side: BorderSide(
            color: isFollowed ? AppColors.signal : AppColors.outlineStrong,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
    );
  }
}

/// Two-letter mark for a show, cut from its name like a record-label stamp.
class ShowMonogram extends StatelessWidget {
  const ShowMonogram({super.key, required this.name, required this.size});

  final String name;
  final double size;

  static String initialsFor(String name) {
    const skip = {'the', 'a', 'an', 'with', 'and', '&', '-', 'show'};
    final words = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && !skip.contains(w.toLowerCase()))
        .toList();
    if (words.isEmpty) return name.isEmpty ? '?' : name[0].toUpperCase();
    final letters = words.take(2).map((w) => w.characters.first.toUpperCase());
    return letters.join();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: AppColors.outlineStrong),
        ),
        child: Text(
          initialsFor(name),
          style: AppTypography.display(
            size: size * 0.46,
            weight: FontWeight.w800,
            color: AppColors.signal,
            height: 1,
          ),
        ),
      ),
    );
  }
}
