import 'package:flutter/material.dart';

import '../../models/episode.dart';
import '../../models/show.dart';
import '../../services/storage_service.dart';
import '../theme/app_theme_tokens.dart';
import 'horizon_painter.dart';
import 'show_art.dart';

/// The feed has no cover images. Use the same landscape on every device,
/// including offline, even if a recording includes the host in its title.
class PlayerHeroCover extends StatelessWidget {
  const PlayerHeroCover(
      {super.key,
      required this.name,
      this.episode,
      this.show,
      this.size,
      this.topInset = 0});

  final String name;
  final Episode? episode;
  final Show? show;
  final double? size;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final thumbnail = size != null;
    final art = episode == null
        ? ShowArt.forName(name)
        : ShowArt.forEpisode(episode!,
            show: show,
            offlineAlternate: show == null &&
                StorageService().usesAlternateArtwork(episode!.id));
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(thumbnail ? AppRadii.sm : 0),
        child: CustomPaint(
          size: thumbnail ? Size.square(size!) : Size.infinite,
          isComplex: true,
          painter: HorizonPainter(art, thumbnail, topInset),
        ),
      ),
    );
  }
}
