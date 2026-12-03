import 'dart:async';

import 'package:flutter/material.dart';

import '../models/scheduled_show.dart';
import '../ui/theme/app_theme_tokens.dart';

class UpcomingBroadcast extends StatefulWidget {
  const UpcomingBroadcast({super.key, required this.schedule});

  final List<ScheduledShow> schedule;

  @override
  State<UpcomingBroadcast> createState() => _UpcomingBroadcastState();
}

class _UpcomingBroadcastState extends State<UpcomingBroadcast> {
  Timer? _timer;

  @override
  void didUpdateWidget(covariant UpcomingBroadcast oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.schedule != oldWidget.schedule) _timer?.cancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final next = widget.schedule
        .where((show) => show.start.isAfter(now))
        .firstOrNull;
    if (next == null) return const SizedBox.shrink();

    if (_timer?.isActive != true) {
      _timer = Timer(next.start.difference(now), () => setState(() {}));
    }

    final start = next.start.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final day = DateUtils.isSameDay(now, start)
        ? ''
        : '${localizations.formatShortDate(start)} · ';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Text(
        'Up next on Bassdrive · ${next.name} · $day${_time(context, start)}',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}

Future<void> showBroadcastSchedule(
  BuildContext context,
  List<ScheduledShow> schedule,
) {
  final now = DateTime.now();
  final today = DateUtils.dateOnly(now);
  final byDay = <DateTime, List<ScheduledShow>>{};
  for (final show in schedule) {
    if (!show.end.isAfter(today)) continue;
    final day = DateUtils.dateOnly(show.start.toLocal());
    byDay.putIfAbsent(day, () => []).add(show);
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) {
      final localizations = MaterialLocalizations.of(context);
      return FractionallySizedBox(
        heightFactor: 0.85,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(
                'Broadcast schedule',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: const Text('Times shown in your local time'),
              trailing: IconButton(
                tooltip: localizations.closeButtonTooltip,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: byDay.isEmpty
                  ? const Center(child: Text('No schedule available'))
                  : ListView(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        for (final MapEntry(key: day, value: shows)
                            in byDay.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                            child: Text(
                              localizations.formatFullDate(day),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          for (final show in shows)
                            ListTile(
                              title: Text(show.name),
                              subtitle: Text(
                                [
                                  _timeRange(context, show),
                                  if (show.location case final location?)
                                    location,
                                ].join(' · '),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      );
    },
  );
}

String _timeRange(BuildContext context, ScheduledShow show) {
  final start = show.start.toLocal();
  final end = show.end.toLocal();
  final endDay = DateUtils.isSameDay(start, end)
      ? ''
      : '${MaterialLocalizations.of(context).formatShortDate(end)} ';
  return '${_time(context, start)} – $endDay${_time(context, end)}';
}

String _time(BuildContext context, DateTime local) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
