import 'package:flutter/material.dart';

import '../models/episode.dart';
import '../services/download_service.dart';
import '../ui/theme/app_theme_tokens.dart';

class EpisodeDownloadButton extends StatefulWidget {
  const EpisodeDownloadButton({
    super.key,
    required this.episode,
    required this.service,
    required this.idleColor,
    this.showLabel = false,
  });

  final Episode episode;
  final DownloadService service;
  final Color idleColor;
  final bool showLabel;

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
    switch (_shown.status) {
      case DownloadStatus.notDownloaded:
        if (widget.showLabel) {
          return Tooltip(
            message: 'Download episode',
            child: TextButton.icon(
              style: TextButton.styleFrom(
                  foregroundColor: widget.idleColor,
                  padding: const EdgeInsets.symmetric(horizontal: 4)),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Download'),
              onPressed: download,
            ),
          );
        }
        return IconButton(
          icon: const Icon(Icons.download_outlined),
          tooltip: 'Download episode',
          color: widget.idleColor,
          onPressed: download,
        );
      case DownloadStatus.downloading:
        return Tooltip(
          message: 'Downloading ${_shown.percent}%',
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  value: _shown.percent / 100,
                  strokeWidth: 2,
                  color: AppColors.signal,
                  backgroundColor: AppColors.outline,
                ),
              ),
            ),
          ),
        );
      case DownloadStatus.downloaded:
        return const IconButton(
          icon: Icon(Icons.download_done),
          tooltip: 'Downloaded',
          disabledColor: AppColors.signal,
          onPressed: null,
        );
      case DownloadStatus.error:
        return IconButton(
          icon: const Icon(Icons.error_outline),
          tooltip: 'Download failed. Retry',
          color: AppColors.error,
          onPressed: download,
        );
    }
  }
}
