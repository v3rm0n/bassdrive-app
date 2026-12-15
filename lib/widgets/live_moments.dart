import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../models/live_moment.dart';
import '../models/show_index.dart';
import '../services/audio_player_service.dart';
import '../services/storage_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import 'action_strip.dart';
import 'interactive_tile.dart';
import 'played_badge.dart';

Future<void> editNote(
    BuildContext context, StorageService storage, LiveMoment moment) async {
  var text = moment.note;
  final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
            title: const Text('Moment note'),
            scrollable: true,
            content: TextFormField(
                initialValue: text,
                autofocus: true,
                maxLength: 300,
                onChanged: (value) => text = value),
            actions: [
              ActionStrip.dialog(children: [
                StripAction(
                    label: 'Cancel',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context)),
                StripAction(
                    label: 'Save',
                    icon: const Icon(Icons.check),
                    color: AppColors.signal,
                    onPressed: () => Navigator.pop(context, text.trim())),
              ]),
            ],
          ));
  if (result != null) {
    moment.note = result;
    await storage.saveMoment(moment);
  }
}

class LiveMoments extends StatefulWidget {
  const LiveMoments(
      {super.key,
      required this.storage,
      required this.player,
      required this.index});
  final StorageService storage;
  final AudioPlayerService player;
  final ValueNotifier<ShowIndex> index;
  @override
  State<LiveMoments> createState() => _LiveMomentsState();
}

class _LiveMomentsState extends State<LiveMoments> {
  Future<void> _update(LiveMoment moment, {bool delete = false}) async {
    await widget.storage.saveMoment(moment, delete: delete);
    if (mounted) setState(() {});
  }

  Future<void> _choose(LiveMoment moment) async {
    var query = '';
    final chosen = await showModalBottomSheet<Episode>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => StatefulBuilder(
            builder: (context, refresh) => ValueListenableBuilder(
                valueListenable: widget.index,
                builder: (context, index, _) {
                  final suggested = moment.suggestions(index);
                  final options = [
                    ...suggested,
                    ...index.episodes.values
                        .where((e) => !suggested.contains(e))
                  ]
                      .where((e) => '${e.show} ${e.displayName}'
                          .toLowerCase()
                          .contains(query))
                      .toList();
                  return Padding(
                      padding: EdgeInsets.only(
                          bottom: MediaQuery.viewInsetsOf(context).bottom),
                      child: Column(children: [
                        TextField(
                            decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Search all recordings'),
                            onChanged: (value) => refresh(
                                () => query = value.trim().toLowerCase())),
                        Expanded(
                            child: ListView.builder(
                                itemCount: options.length,
                                itemBuilder: (context, i) {
                                  final e = options[i];
                                  return InteractiveTile(
                                      title: Text(e.show),
                                      subtitle: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(e.displayName),
                                            EpisodePlayedBadge(
                                                episode: e,
                                                storage: widget.storage),
                                          ]),
                                      leading: suggested.contains(e)
                                          ? const Icon(Icons.star_outline)
                                          : null,
                                      onTap: () => Navigator.pop(context, e));
                                })),
                        if (options.isEmpty) const Text('No recordings found'),
                        StripAction(
                            onPressed: () => Navigator.pop(context),
                            label: 'Cancel',
                            icon: const Icon(Icons.close)),
                      ]));
                })));
    if (chosen != null) {
      moment.selection = chosen;
      moment.adjustment = 0;
      await _update(moment);
    }
  }

  Widget _row(LiveMoment moment, ShowIndex index) {
    final matches = moment.suggestions(index);
    final episode =
        moment.selection ?? (matches.length == 1 ? matches.single : null);
    final offset = episode == null ? null : moment.offset(episode);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  moment.title ??
                      moment.shows.firstOrNull?.name ??
                      'Bassdrive Live',
                  style: Theme.of(context).textTheme.titleMedium),
              Text(moment.time.toLocal().toString().split('.').first),
              if (moment.note.isNotEmpty) Text(moment.note),
              const Divider(),
              Text(episode != null
                  ? '${episode.show} · ${episode.displayName}'
                  : matches.isEmpty
                      ? 'Waiting for a recording'
                      : '${matches.length} possible recordings'),
              if (episode != null)
                EpisodePlayedBadge(episode: episode, storage: widget.storage),
              if (episode != null && offset != null) ...[
                const SizedBox(height: AppSpacing.sm),
                ActionStrip(raised: true, children: [
                  StripAction(
                      label: '−10 s',
                      tooltip: '10 seconds earlier',
                      icon: const Icon(Icons.replay_10),
                      onPressed: offset == Duration.zero
                          ? null
                          : () => _update(moment..adjustment -= 10)),
                  StripAction(
                      icon: const Icon(Icons.play_arrow_rounded),
                      color: AppColors.signal,
                      label:
                          'Play at ${offset.inMinutes}:${(offset.inSeconds % 60).toString().padLeft(2, "0")}',
                      onPressed: () {
                        widget.player
                            .playEpisode(episode, startPosition: offset);
                        Navigator.pop(context);
                      }),
                  StripAction(
                      label: '+10 s',
                      tooltip: '10 seconds later',
                      icon: const Icon(Icons.forward_10),
                      onPressed: () => _update(moment..adjustment += 10)),
                ]),
              ],
              const SizedBox(height: AppSpacing.sm),
              ActionStrip(raised: true, children: [
                StripAction(
                    icon: const Icon(Icons.library_music_outlined),
                    onPressed: () => _choose(moment),
                    label: episode == null
                        ? 'Choose recording'
                        : 'Change recording'),
                StripAction(
                    icon: const Icon(Icons.edit_note),
                    label: 'Edit note',
                    tooltip: 'Edit note',
                    onPressed: () async {
                      await editNote(context, widget.storage, moment);
                      if (mounted) setState(() {});
                    }),
                StripAction(
                    tooltip: 'Delete moment',
                    label: 'Delete',
                    color: AppColors.error,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _update(moment, delete: true)),
              ]),
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final moments = widget.storage.moments;
    return Scaffold(
        appBar: AppBar(title: const Text('Saved moments')),
        body: moments.isEmpty
            ? const Center(child: Text('Save a moment while listening live.'))
            : ValueListenableBuilder(
                valueListenable: widget.index,
                builder: (context, index, _) => ListView.builder(
                    itemCount: moments.length,
                    itemBuilder: (context, i) => _row(moments[i], index))));
  }
}
