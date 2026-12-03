import 'dart:async';

import 'package:flutter/material.dart';

import '../models/scheduled_show.dart';
import '../models/show.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../utils/copy_link.dart';

/// Resolves a [ScheduledShow] to its matching archive [Show], if one exists.
Show? matchArchiveShow(ScheduledShow scheduled, Iterable<Show> archiveShows) {
  final target = _normalizeShowName(scheduled.name);
  if (target.isEmpty) return null;

  for (final show in archiveShows) {
    final full = _normalizeShowName(show.name);
    if (full == target) return show;

    final base = _normalizeShowName(_stripHostSuffix(show.name));
    if (base == target) return show;
  }
  return null;
}

String _stripHostSuffix(String name) {
  final match = RegExp(r'\s+(?:-|with)\s+', caseSensitive: false)
      .firstMatch(name);
  return match == null ? name : name.substring(0, match.start);
}

String _normalizeShowName(String name) {
  final collapsed = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  return collapsed.replaceFirst(RegExp(r'^the\s+'), '');
}

enum _SlotPhase { aired, onAir, upNext, upcoming }

/// Compact, interactive broadcast readout on the Radio deck showing what is
/// up next (or currently on air if it is the last scheduled slot) and opening
/// the full broadcast schedule on tap.
class UpcomingBroadcast extends StatefulWidget {
  const UpcomingBroadcast({
    super.key,
    required this.schedule,
    this.onTap,
    this.clock = DateTime.now,
  });

  final List<ScheduledShow> schedule;
  final VoidCallback? onTap;
  final DateTime Function() clock;

  @override
  State<UpcomingBroadcast> createState() => _UpcomingBroadcastState();
}

class _UpcomingBroadcastState extends State<UpcomingBroadcast> {
  Timer? _timer;

  @override
  void didUpdateWidget(covariant UpcomingBroadcast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.schedule != oldWidget.schedule) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _scheduleNextTick(DateTime now, DateTime boundary) {
    _timer?.cancel();
    final untilBoundary = boundary.difference(now);
    if (untilBoundary <= Duration.zero) return;

    // Refresh countdown labels each minute when within 24 hours; otherwise wait
    // until the slot boundary.
    final delay = untilBoundary <= const Duration(hours: 24)
        ? Duration(seconds: 60 - now.second)
        : untilBoundary;
    final clamped = delay < untilBoundary ? delay : untilBoundary;
    _timer = Timer(clamped, () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final upcoming =
        widget.schedule.where((show) => show.start.isAfter(now)).toList();
    final current = widget.schedule
        .where((show) => !now.isBefore(show.start) && now.isBefore(show.end))
        .toList();

    if (upcoming.isEmpty && current.isEmpty) {
      return const SizedBox.shrink();
    }

    final isFallbackOnAir = upcoming.isEmpty;
    final primary = isFallbackOnAir ? current.first : upcoming.first;
    final sharedSlotCount = isFallbackOnAir
        ? current.length
        : upcoming.where((s) => s.start == primary.start).length;

    final boundary = isFallbackOnAir ? primary.end : primary.start;
    _scheduleNextTick(now, boundary);

    final accentColor = isFallbackOnAir ? AppColors.onAir : AppColors.signal;
    final badgeFill =
        isFallbackOnAir ? AppColors.onAirSurface : AppColors.signalSurface;
    final kickerLabel = isFallbackOnAir ? 'ON AIR' : 'UP NEXT';

    final timeMeta = isFallbackOnAir
        ? 'until ${_formatTime(context, primary.end.toLocal())}'
        : _formatUpcomingMeta(context, now, primary.start.toLocal());

    final showLabel = sharedSlotCount > 1
        ? '${primary.name} +${sharedSlotCount - 1}'
        : primary.name;

    final pill = Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        side: BorderSide(
          color: isFallbackOnAir
              ? AppColors.onAir.withValues(alpha: 0.45)
              : AppColors.outline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        hoverColor: AppColors.surfaceRaised,
        splashColor: AppColors.signalSurface,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 9,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeFill,
                  borderRadius: BorderRadius.circular(AppRadii.xs),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isFallbackOnAir) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.onAir,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      kickerLabel,
                      style: AppTypography.kicker(
                        size: 9.5,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: AppColors.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      timeMeta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontFeatures: AppTypography.tabular,
                          ),
                    ),
                  ],
                ),
              ),
              if (widget.onTap != null) ...[
                const SizedBox(width: AppSpacing.xs),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Tooltip(
        message: widget.onTap != null ? 'Open broadcast schedule' : '',
        child: Semantics(
          button: widget.onTap != null,
          label: '$kickerLabel: $showLabel, $timeMeta',
          child: pill,
        ),
      ),
    );
  }
}

/// Opens the studio-styled Bassdrive broadcast schedule bottom sheet.
Future<void> showBroadcastSchedule(
  BuildContext context,
  List<ScheduledShow> schedule, {
  Iterable<Show> archiveShows = const [],
  Set<String> followedShowIds = const {},
  void Function(Show show)? onOpenShow,
  VoidCallback? onTuneLive,
  DateTime Function() clock = DateTime.now,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    constraints: const BoxConstraints(maxWidth: 680),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
    ),
    builder: (context) => _BroadcastScheduleSheet(
      schedule: schedule,
      archiveShows: archiveShows.toList(growable: false),
      followedShowIds: followedShowIds,
      onOpenShow: onOpenShow,
      onTuneLive: onTuneLive,
      clock: clock,
    ),
  );
}

class _BroadcastScheduleSheet extends StatefulWidget {
  const _BroadcastScheduleSheet({
    required this.schedule,
    required this.archiveShows,
    required this.followedShowIds,
    required this.onOpenShow,
    required this.onTuneLive,
    required this.clock,
  });

  final List<ScheduledShow> schedule;
  final List<Show> archiveShows;
  final Set<String> followedShowIds;
  final void Function(Show show)? onOpenShow;
  final VoidCallback? onTuneLive;
  final DateTime Function() clock;

  @override
  State<_BroadcastScheduleSheet> createState() =>
      _BroadcastScheduleSheetState();
}

class _BroadcastScheduleSheetState extends State<_BroadcastScheduleSheet> {
  late final Map<DateTime, List<ScheduledShow>> _byDay;
  late final List<DateTime> _days;
  late final Map<ScheduledShow, Show?> _matchedShows;
  late DateTime? _selectedDay;
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    final now = widget.clock();
    final today = DateUtils.dateOnly(now);

    final byDay = <DateTime, List<ScheduledShow>>{};
    final matched = <ScheduledShow, Show?>{};
    for (final show in widget.schedule) {
      if (!show.end.isAfter(today)) continue;
      final day = DateUtils.dateOnly(show.start.toLocal());
      byDay.putIfAbsent(day, () => []).add(show);
      if (widget.archiveShows.isNotEmpty) {
        matched[show] = matchArchiveShow(show, widget.archiveShows);
      }
    }

    _byDay = byDay;
    _days = byDay.keys.toList()..sort();
    _matchedShows = matched;
    _selectedDay = _pickInitialDay(now);

    if (_days.isNotEmpty) {
      _tickTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) {
          if (mounted) setState(() {});
        },
      );
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  DateTime? _pickInitialDay(DateTime now) {
    if (_days.isEmpty) return null;
    final liveDay = _findLiveDay(now);
    if (liveDay != null) return liveDay;

    for (final day in _days) {
      if (_byDay[day]!.any((show) => show.start.isAfter(now))) {
        return day;
      }
    }
    return _days.first;
  }

  DateTime? _findLiveDay(DateTime now) {
    for (final day in _days) {
      if (_byDay[day]!.any((s) => _isOnAir(s, now))) {
        return day;
      }
    }
    return null;
  }

  DateTime? _findNextStart(DateTime now) {
    for (final day in _days) {
      for (final show in _byDay[day]!) {
        if (show.start.isAfter(now)) return show.start;
      }
    }
    return null;
  }

  bool _isOnAir(ScheduledShow show, DateTime now) =>
      !now.isBefore(show.start) && now.isBefore(show.end);

  _SlotPhase _phaseFor(
    ScheduledShow show,
    DateTime now,
    DateTime? nextStart,
  ) {
    if (_isOnAir(show, now)) return _SlotPhase.onAir;
    if (!show.end.isAfter(now)) return _SlotPhase.aired;
    if (nextStart != null && show.start == nextStart) return _SlotPhase.upNext;
    return _SlotPhase.upcoming;
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.clock();
    final localizations = MaterialLocalizations.of(context);
    final tzName = now.timeZoneName.trim();
    final showTz = tzName.isNotEmpty && tzName.length <= 6;
    final headerKicker =
        showTz ? 'LIVE LINEUP · LOCAL TIME ($tzName)' : 'LIVE LINEUP · LOCAL TIME';

    final selectedDay = _selectedDay;
    final dayShows =
        selectedDay == null ? const <ScheduledShow>[] : _byDay[selectedDay]!;
    final liveDay = _findLiveDay(now);
    final nextStart = _findNextStart(now);
    final showJumpToLive =
        liveDay != null && selectedDay != null && liveDay != selectedDay;

    return FractionallySizedBox(
      heightFactor: 0.88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headerKicker,
                        style: AppTypography.kicker(
                          size: 10.5,
                          color: AppColors.signal,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Broadcast schedule',
                        style: AppTypography.display(
                          size: 30,
                          weight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: localizations.closeButtonTooltip,
                  icon: const Icon(Icons.close),
                  color: AppColors.textSecondary,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          if (_days.length > 1)
            _DaySelectorStrip(
              days: _days,
              selectedDay: selectedDay!,
              now: now,
              liveDay: liveDay,
              onSelectDay: (day) => setState(() => _selectedDay = day),
            ),
          if (selectedDay != null)
            _DaySectionBar(
              day: selectedDay,
              now: now,
              showCount: dayShows.length,
              showJumpToLive: showJumpToLive,
              onJumpToLive: liveDay == null
                  ? null
                  : () => setState(() => _selectedDay = liveDay),
            ),
          Expanded(
            child: _days.isEmpty
                ? const _EmptyScheduleView()
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      0,
                      AppSpacing.xs,
                      0,
                      MediaQuery.paddingOf(context).bottom + AppSpacing.md,
                    ),
                    itemCount: dayShows.length,
                    itemBuilder: (context, index) {
                      final show = dayShows[index];
                      final phase = _phaseFor(show, now, nextStart);
                      final matchedShow = _matchedShows[show];
                      final isFollowed = matchedShow != null &&
                          widget.followedShowIds.contains(matchedShow.id);

                      return _ScheduledShowRow(
                        show: show,
                        phase: phase,
                        now: now,
                        isFollowed: isFollowed,
                        matchedArchiveShow: matchedShow,
                        onOpenArchive:
                            matchedShow != null && widget.onOpenShow != null
                                ? () {
                                    Navigator.pop(context);
                                    widget.onOpenShow!(matchedShow);
                                  }
                                : null,
                        onTuneLive: phase == _SlotPhase.onAir &&
                                widget.onTuneLive != null
                            ? () {
                                Navigator.pop(context);
                                widget.onTuneLive!();
                              }
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DaySelectorStrip extends StatelessWidget {
  const _DaySelectorStrip({
    required this.days,
    required this.selectedDay,
    required this.now,
    required this.liveDay,
    required this.onSelectDay,
  });

  final List<DateTime> days;
  final DateTime selectedDay;
  final DateTime now;
  final DateTime? liveDay;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(now);
    final yesterday = today.subtract(const Duration(days: 1));
    final firstMonth = days.first.month;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SizedBox(
        height: 62,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          itemCount: days.length,
          separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.xs),
          itemBuilder: (context, index) {
            final day = days[index];
            final isSelected = day == selectedDay;
            final isLiveDay = day == liveDay;
            final weekdayLabel = day == today
                ? 'TODAY'
                : (day == yesterday ? 'YEST' : _shortWeekday(day.weekday));
            final showMonth = day.month != firstMonth && day.day == 1;
            final dateLabel = showMonth
                ? '${day.day} ${_shortMonth(day.month)}'
                : '${day.day}';

            return Semantics(
              button: true,
              selected: isSelected,
              label: MaterialLocalizations.of(context).formatFullDate(day),
              child: Material(
                color: isSelected
                    ? AppColors.signalSurface
                    : AppColors.background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  side: BorderSide(
                    color: isSelected ? AppColors.signal : AppColors.outline,
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onSelectDay(day),
                  hoverColor: AppColors.surfaceRaised,
                  splashColor: AppColors.signalSurface,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 64),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 7,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isLiveDay) ...[
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: AppColors.onAir,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.onAirGlow,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                weekdayLabel,
                                style: AppTypography.kicker(
                                  size: 9.5,
                                  color: isSelected
                                      ? AppColors.signal
                                      : AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            dateLabel,
                            style: AppTypography.display(
                              size: 22,
                              weight: FontWeight.w800,
                              color: isSelected
                                  ? AppColors.textPrimary
                                  : AppColors.textSecondary,
                              height: 1.0,
                            ).copyWith(fontFeatures: AppTypography.tabular),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DaySectionBar extends StatelessWidget {
  const _DaySectionBar({
    required this.day,
    required this.now,
    required this.showCount,
    required this.showJumpToLive,
    required this.onJumpToLive,
  });

  final DateTime day;
  final DateTime now;
  final int showCount;
  final bool showJumpToLive;
  final VoidCallback? onJumpToLive;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(now);
    final tomorrow = today.add(const Duration(days: 1));
    final prefix = day == today
        ? 'TODAY · '
        : (day == tomorrow ? 'TOMORROW · ' : '');
    final formattedDate =
        MaterialLocalizations.of(context).formatFullDate(day).toUpperCase();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 8,
      ),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border.symmetric(
          horizontal: BorderSide(color: AppColors.outline),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$prefix$formattedDate',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.kicker(
                size: 10.5,
                color: AppColors.signal,
              ),
            ),
          ),
          if (showJumpToLive && onJumpToLive != null) ...[
            const SizedBox(width: AppSpacing.xs),
            InkWell(
              onTap: onJumpToLive,
              borderRadius: BorderRadius.circular(AppRadii.xs),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.onAirSurface,
                  borderRadius: BorderRadius.circular(AppRadii.xs),
                  border: Border.all(
                    color: AppColors.onAir.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: AppColors.onAir,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'ON AIR',
                      style: AppTypography.kicker(
                        size: 9.5,
                        color: AppColors.onAir,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(width: AppSpacing.xs),
          Text(
            '$showCount ${showCount == 1 ? 'SHOW' : 'SHOWS'}',
            style: AppTypography.kicker(
              size: 10.5,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduledShowRow extends StatelessWidget {
  const _ScheduledShowRow({
    required this.show,
    required this.phase,
    required this.now,
    required this.isFollowed,
    required this.matchedArchiveShow,
    required this.onOpenArchive,
    required this.onTuneLive,
  });

  final ScheduledShow show;
  final _SlotPhase phase;
  final DateTime now;
  final bool isFollowed;
  final Show? matchedArchiveShow;
  final VoidCallback? onOpenArchive;
  final VoidCallback? onTuneLive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startLocal = show.start.toLocal();
    final endLocal = show.end.toLocal();
    final crossesMidnight = !DateUtils.isSameDay(startLocal, endLocal);
    final duration = show.end.difference(show.start);
    final durationLabel = _formatDurationShort(duration);

    final isOnAir = phase == _SlotPhase.onAir;
    final isUpNext = phase == _SlotPhase.upNext;
    final isAired = phase == _SlotPhase.aired;
    final isFeatured = isOnAir || isUpNext;

    final accentColor = switch (phase) {
      _SlotPhase.onAir => AppColors.onAir,
      _SlotPhase.upNext => AppColors.signal,
      _SlotPhase.upcoming => AppColors.outlineStrong,
      _SlotPhase.aired => AppColors.outline,
    };

    final startTimeColor = switch (phase) {
      _SlotPhase.onAir => AppColors.onAir,
      _SlotPhase.upNext => AppColors.signal,
      _SlotPhase.upcoming => AppColors.textPrimary,
      _SlotPhase.aired => AppColors.textMuted,
    };

    final titleColor = isAired ? AppColors.textSecondary : AppColors.textPrimary;

    final progress = isOnAir && duration > Duration.zero
        ? (now.difference(show.start).inMilliseconds / duration.inMilliseconds)
            .clamp(0.0, 1.0)
        : null;
    final use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final timeColumnWidth = (use24Hour ? 54.0 : 72.0) * textScale;

    final rowContent = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Time rail
          SizedBox(
            width: timeColumnWidth,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatTime(context, startLocal),
                  maxLines: 1,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: startTimeColor,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatTime(context, endLocal),
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          // Status accent bar
          Container(
            width: isFeatured ? 3 : 2,
            margin: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(AppRadii.xs),
              boxShadow: isOnAir
                  ? const [
                      BoxShadow(
                        color: AppColors.onAirGlow,
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          // Main show details
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isOnAir || isUpNext || isAired || isFollowed) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (isOnAir)
                        const _StatusBadge(
                          label: 'ON AIR NOW',
                          color: AppColors.onAir,
                          fill: AppColors.onAirSurface,
                          showLiveDot: true,
                        ),
                      if (isOnAir)
                        Text(
                          '${_formatRelativeDuration(show.end.difference(now))} left',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppTypography.tabular,
                          ),
                        ),
                      if (isUpNext)
                        const _StatusBadge(
                          label: 'UP NEXT',
                          color: AppColors.signal,
                          fill: AppColors.signalSurface,
                        ),
                      if (isUpNext &&
                          show.start.difference(now) <=
                              const Duration(hours: 24))
                        Text(
                          'in ${_formatRelativeDuration(show.start.difference(now))}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.signal,
                            fontWeight: FontWeight.w600,
                            fontFeatures: AppTypography.tabular,
                          ),
                        ),
                      if (isAired)
                        Text(
                          'AIRED',
                          style: AppTypography.kicker(
                            size: 9.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      if (isFollowed)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: AppColors.signal,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              'FOLLOWING',
                              style: AppTypography.kicker(
                                size: 9.5,
                                color: AppColors.signal,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                ],
                Text(
                  show.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (show.location case final location?)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.place_outlined,
                            size: 13,
                            color: isAired
                                ? AppColors.textMuted
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              location,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isAired
                                    ? AppColors.textMuted
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (show.location != null)
                      Text(
                        '·',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    Text(
                      crossesMidnight ? '$durationLabel · +1d' : durationLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Trailing action
          if (onTuneLive != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Center(
              child: FilledButton.icon(
                onPressed: onTuneLive,
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: const Text('Live'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.onAir,
                  foregroundColor: AppColors.textPrimary,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                ),
              ),
            ),
          ] else if (onOpenArchive != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Center(
              child: Tooltip(
                message: 'Open show archive',
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    border: Border.all(color: AppColors.outline),
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                    size: 18,
                  ),
                ),
              ),
            ),
          ] else if (show.url case final url?) ...[
            const SizedBox(width: AppSpacing.xxs),
            Center(
              child: IconButton(
                icon: const Icon(Icons.link_rounded, size: 18),
                tooltip: 'Copy show link',
                color: AppColors.textMuted,
                visualDensity: VisualDensity.compact,
                onPressed: () => copyLink(
                  context,
                  url,
                  successMessage: 'Show link copied',
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (isFeatured) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 5,
        ),
        child: Material(
          color: isOnAir
              ? Color.alphaBlend(
                  AppColors.onAir.withValues(alpha: 0.09),
                  AppColors.surfaceRaised,
                )
              : AppColors.surfaceRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
            side: BorderSide(
              color: isOnAir
                  ? AppColors.onAir.withValues(alpha: 0.55)
                  : AppColors.signal.withValues(alpha: 0.4),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onOpenArchive,
            hoverColor: AppColors.surfaceOverlay.withValues(alpha: 0.5),
            splashColor: AppColors.signalSurface,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 12,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  rowContent,
                  if (progress != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        color: AppColors.onAir,
                        backgroundColor: AppColors.outline,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpenArchive,
        hoverColor: AppColors.surfaceRaised.withValues(alpha: 0.5),
        splashColor: AppColors.signalSurface,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.outline)),
          ),
          child: rowContent,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.color,
    required this.fill,
    this.showLiveDot = false,
  });

  final String label;
  final Color color;
  final Color fill;
  final bool showLiveDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadii.xs),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLiveDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.onAirGlow,
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AppTypography.kicker(size: 9.5, color: color),
          ),
        ],
      ),
    );
  }
}

class _EmptyScheduleView extends StatelessWidget {
  const _EmptyScheduleView();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.outlineStrong),
              ),
              child: const Icon(
                Icons.event_busy_outlined,
                color: AppColors.textMuted,
                size: 24,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No schedule available',
              style: AppTypography.display(size: 26, weight: FontWeight.w800),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Check back soon for the upcoming Bassdrive broadcast lineup.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

String _formatUpcomingMeta(
  BuildContext context,
  DateTime now,
  DateTime startLocal,
) {
  final time = _formatTime(context, startLocal);
  final delta = startLocal.difference(now);
  if (DateUtils.isSameDay(now, startLocal)) {
    return '$time · in ${_formatRelativeDuration(delta)}';
  }
  final tomorrow = DateUtils.dateOnly(now).add(const Duration(days: 1));
  if (DateUtils.dateOnly(startLocal) == tomorrow) {
    return 'Tomorrow · $time';
  }
  return '${_shortWeekday(startLocal.weekday)} · $time';
}

String _formatRelativeDuration(Duration duration) {
  final totalMinutes = (duration.inSeconds / 60).ceil().clamp(1, 999999);
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

String _formatDurationShort(Duration duration) {
  final totalMinutes = duration.inMinutes;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

String _formatTime(BuildContext context, DateTime local) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

String _shortWeekday(int weekday) => const [
      'MON',
      'TUE',
      'WED',
      'THU',
      'FRI',
      'SAT',
      'SUN',
    ][weekday - 1];

String _shortMonth(int month) => const [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ][month - 1];
