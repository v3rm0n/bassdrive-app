import 'package:flutter/material.dart';

import '../theme/app_theme_tokens.dart';
import 'horizon_painter.dart';
import 'show_art.dart';

/// The feed has no cover images. Use the same landscape on every device,
/// including offline, even if a recording includes the host in its title.
class PlayerHeroCover extends StatelessWidget {
  const PlayerHeroCover(
      {super.key, required this.name, this.size, this.topInset = 0});

  final String name;
  final double? size;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final thumbnail = size != null;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(thumbnail ? AppRadii.sm : 0),
        child: CustomPaint(
          size: thumbnail ? Size.square(size!) : Size.infinite,
          isComplex: true,
          painter: HorizonPainter(ShowArt.forName(name), thumbnail, topInset),
        ),
      ),
    );
  }
}
