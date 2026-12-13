import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../services/download_service.dart';
import '../ui/theme/app_theme_tokens.dart';
import 'action_strip.dart';

class EpisodeDownloadButton extends StatefulWidget {
  const EpisodeDownloadButton({
    super.key,
    required this.episode,
    required this.service,
  });

  final Episode episode;
  final DownloadService service;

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

  Future<void> download() async {
    final service = widget.service;
    final episode = widget.episode;
    await service.downloadEpisode(episode, type: DownloadType.manual);
    if (!mounted ||
        widget.episode.id != episode.id ||
        widget.service != service) {
      return;
    }
    if (service.downloadProgress[episode.id]?.error ==
        DownloadService.storageLimitMessage) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(DownloadService.storageLimitMessage)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return switch (_shown.status) {
      DownloadStatus.notDownloaded => StripAction(
          icon: const Icon(Icons.download_outlined),
          label: 'Download',
          tooltip: 'Download episode',
          onPressed: download,
        ),
      DownloadStatus.downloading => StripAction(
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
      DownloadStatus.downloaded => const StripAction(
          label: 'Downloaded',
          tooltip: 'Downloaded',
          icon: Icon(Icons.download_done),
          color: AppColors.signal,
          onPressed: null,
        ),
      DownloadStatus.error => StripAction(
          icon: const Icon(Icons.error_outline),
          color: AppColors.error,
          label: 'Retry',
          tooltip: 'Download failed. Retry',
          onPressed: download,
        ),
    };
  }
}
