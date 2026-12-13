import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/show.dart';
import '../ui/player/player_hero_cover.dart';
import '../ui/theme/app_theme_tokens.dart';

class ShowListItem extends StatelessWidget {
  final Show show;
  final VoidCallback onTap;
  final String? dayLabel;
  final bool isFollowed;
  final VoidCallback? onToggleFollow;
  final Widget? playback;
  final Episode? recording;

  const ShowListItem({
    super.key,
    required this.show,
    required this.onTap,
    this.dayLabel,
    this.isFollowed = false,
    this.onToggleFollow,
    this.playback,
    this.recording,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = show.episodes.length;
    final date = (recording ?? show.episodes.firstOrNull)?.date;
    final when = date == null
        ? null
        : '${date.day} ${Episode.monthNames[date.month - 1].substring(0, 3)} ${date.year}';
    // Many sets repeat "Show - Host" as "Show with Host". Keep the
    // broadcast date and any genuinely distinct title visible instead.
    final parts = show.name.split(' - ');
    final title = recording?.title;
    final repeatsShow = title == show.name || title == parts.join(' with ');
    final showHost = repeatsShow && parts.length == 2;
    final meta = [
      if (dayLabel != null) dayLabel!,
      if (showHost) parts.last,
      if (recording == null) '$count ${count == 1 ? 'set' : 'sets'}',
      if (when != null) recording == null ? 'Latest $when' : when,
      if (title != null && !repeatsShow) title,
      if (recording != null && when == null && repeatsShow) 'Undated set',
    ];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.outline))),
          child: Row(children: [
            PlayerHeroCover(name: show.name, size: 48),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(showHost ? parts.first : show.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(meta.join(' · '),
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ])),
            if (onToggleFollow != null)
              IconButton(
                tooltip: isFollowed ? 'Unfollow show' : 'Follow show',
                onPressed: onToggleFollow,
                icon: CircleAvatar(
                    radius: 15,
                    backgroundColor: isFollowed
                        ? AppColors.signalSurface
                        : AppColors.surface,
                    child: Icon(
                        isFollowed ? Icons.check_rounded : Icons.add_rounded,
                        color: isFollowed
                            ? AppColors.signal
                            : AppColors.textSecondary,
                        size: 19)),
              ),
            if (playback != null) playback!,
          ]),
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
    final foreground = isFollowed ? AppColors.signal : AppColors.textSecondary;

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
