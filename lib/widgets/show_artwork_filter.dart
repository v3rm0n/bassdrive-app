import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../models/show.dart';
import '../ui/player/player_hero_cover.dart';
import '../ui/theme/app_theme_tokens.dart';
import '../ui/theme/interaction.dart';

class ShowArtworkFilter extends StatelessWidget {
  const ShowArtworkFilter(
      {super.key,
      required this.heading,
      required this.shows,
      required this.selectedId,
      required this.onChanged,
      this.onOpen});

  final String heading;
  final List<Show> shows;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  final ValueChanged<Show>? onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Text(heading,
              style: AppTypography.kicker(color: AppColors.signal))),
      SizedBox(
        height: 148 + MediaQuery.textScalerOf(context).scale(13) * 1.6,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
            ...ScrollConfiguration.of(context).dragDevices,
            PointerDeviceKind.mouse,
          }),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            itemCount: shows.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final show = shows[index];
              final active = selectedId == show.id;
              return Semantics(
                selected: active,
                button: true,
                label: show.name,
                onLongPressHint: onOpen == null ? null : 'Open show details',
                child: AppInkWell(
                  key: ValueKey('filter-${show.id}'),
                  onTap: () => onChanged(active ? null : show.id),
                  onLongPress: onOpen == null ? null : () => onOpen!(show),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md)),
                  child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      width: 138,
                      child: Column(children: [
                        Stack(children: [
                          Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      width: 2,
                                      color: active
                                          ? AppColors.signal
                                          : Colors.transparent)),
                              child:
                                  PlayerHeroCover(name: show.name, size: 114)),
                          if (active)
                            const Positioned(
                                right: 11,
                                top: 11,
                                child: CircleAvatar(
                                    radius: 10,
                                    backgroundColor: AppColors.signal,
                                    child: Icon(Icons.check_rounded,
                                        size: 16, color: AppColors.onSignal))),
                        ]),
                        const SizedBox(height: 4),
                        ExcludeSemantics(
                            child: Text(show.name.split(' - ').first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                        fontSize: 13,
                                        color: active
                                            ? AppColors.signal
                                            : AppColors.textPrimary))),
                      ])),
                ),
              );
            },
          ),
        ),
      ),
      if (selectedId != null)
        Container(
          color: AppColors.surface,
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: Row(children: [
            Expanded(
                child: Text(selectedId!.toUpperCase(),
                    style: AppTypography.kicker(color: AppColors.signal),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis)),
            TextButton.icon(
              onPressed: () => onChanged(null),
              icon: const Icon(Icons.close_rounded, size: 16),
              label: const Text('All shows'),
            ),
          ]),
        ),
    ]);
  }
}
