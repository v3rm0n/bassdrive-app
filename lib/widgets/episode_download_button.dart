import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../services/download_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import 'action_strip.dart';
import 'interactive_tile.dart';

Future<void> downloadEpisodeWithFeedback(
    BuildContext context, Episode episode, DownloadService service) async {
  await service.downloadEpisode(episode, type: DownloadType.manual);
  if (context.mounted &&
      service.downloadProgress[episode.id]?.error ==
          DownloadService.storageLimitMessage) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(DownloadService.storageLimitMessage)),
    );
  }
}

class EpisodeDownloadMenuItem extends PopupMenuEntry<String> {
  const EpisodeDownloadMenuItem(
      {super.key, required this.episode, required this.service});

  final Episode episode;
  final DownloadService service;

  @override
  double get height => kMinInteractiveDimension;

  @override
  bool represents(String? value) => value == 'download';

  @override
  State<EpisodeDownloadMenuItem> createState() =>
      _EpisodeDownloadMenuItemState();
}

class _EpisodeDownloadMenuItemState extends State<EpisodeDownloadMenuItem> {
  @override
  Widget build(BuildContext context) => EpisodeDownloadButton(
      episode: widget.episode, service: widget.service, inMenu: true);
}

class EpisodeDownloadButton extends StatefulWidget {
  const EpisodeDownloadButton({
    super.key,
    required this.episode,
    required this.service,
    this.inMenu = false,
  });

  final Episode episode;
  final DownloadService service;
  final bool inMenu;

  @override
  State<EpisodeDownloadButton> createState() => _EpisodeDownloadButtonState();
}

class _EpisodeDownloadButtonState extends State<EpisodeDownloadButton> {
  late ({DownloadStatus status, int percent}) _shown;

  ({DownloadStatus status, int percent}) _read() {
    final id = widget.episode.id;
    final service = widget.service;
    return (
      status: service.getManualDownloadStatus(id),
      percent: (service.getDownloadProgress(id) * 100).floor(),
    );
  }

  @override
  void initState() {
    super.initState();
    _shown = _read();
    widget.service.addListener(_sync);
  }

  @override
  void didUpdateWidget(EpisodeDownloadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.service != oldWidget.service) {
      oldWidget.service.removeListener(_sync);
      widget.service.addListener(_sync);
    }
    _shown = _read();
  }

  void _sync() {
    final next = _read();
    if (next != _shown) setState(() => _shown = next);
  }

  @override
  void dispose() {
    widget.service.removeListener(_sync);
    super.dispose();
  }

  Future<void> download() =>
      downloadEpisodeWithFeedback(context, widget.episode, widget.service);

  @override
  Widget build(BuildContext context) {
    Widget action({
      required Widget icon,
      required String label,
      required String tooltip,
      required VoidCallback? onPressed,
      Color? color,
    }) {
      if (!widget.inMenu) {
        return StripAction(
            icon: icon,
            label: label,
            tooltip: tooltip,
            color: color,
            onPressed: onPressed);
      }
      return AppMenuItem<String>(
        value: 'download',
        enabled: onPressed != null,
        child: Row(children: [
          IconTheme.merge(
              data: IconThemeData(size: 20, color: color), child: icon),
          const SizedBox(width: AppSpacing.sm),
          Text(label, style: TextStyle(color: color)),
        ]),
      );
    }

    return switch (_shown.status) {
      DownloadStatus.notDownloaded => action(
          icon: const Icon(Icons.download_outlined),
          label: 'Download',
          tooltip: 'Download episode',
          onPressed: download,
        ),
      DownloadStatus.downloading => action(
          label: '${_shown.percent}%',
          tooltip: 'Downloading ${_shown.percent}%',
          color: AppColors.signal,
          icon: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              value: _shown.percent / 100,
              strokeWidth: 2,
              color: AppColors.signal,
              backgroundColor: AppColors.outline,
            ),
          ),
          onPressed: null,
        ),
      DownloadStatus.downloaded => action(
          label: 'Downloaded',
          tooltip: 'Downloaded',
          icon: const Icon(Icons.download_done),
          color: AppColors.signal,
          onPressed: null,
        ),
      DownloadStatus.error => action(
          icon: const Icon(Icons.error_outline),
          color: AppColors.error,
          label: 'Retry',
          tooltip: 'Download failed. Retry',
          onPressed: download,
        ),
    };
  }
}
