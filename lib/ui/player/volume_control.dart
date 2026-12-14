import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/audio_player_service.dart';
import '../theme/app_theme_tokens.dart';
import '../theme/interaction.dart';

class VolumeControl extends StatelessWidget {
  const VolumeControl({super.key, required this.playerService});

  final AudioPlayerService playerService;

  @override
  Widget build(BuildContext context) {
    final player = playerService;
    final volume = player.effectiveVolume;
    final percent = (volume * 100).round();
    final icon = switch (volume) {
      0 => Icons.volume_off_rounded,
      < 0.5 => Icons.volume_down_rounded,
      _ => Icons.volume_up_rounded,
    };

    return LayoutBuilder(builder: (context, bounds) {
      final compact = bounds.maxWidth < 240;
      return Row(children: [
        IconButton(
          icon: Icon(icon,
              size: compact ? 18 : 21,
              color: volume == 0 ? AppColors.signal : AppColors.textSecondary),
          tooltip: player.isMuted ? 'Unmute' : 'Mute',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: player.toggleMute,
        ),
        SizedBox(width: compact ? 6 : AppSpacing.xs),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: compact ? 20 : 27,
              padding: EdgeInsets.zero,
              trackShape: _SignalBars(compact: compact),
              activeTrackColor: AppColors.signal,
              inactiveTrackColor: AppColors.outlineStrong,
              thumbShape: SliderComponentShape.noThumb,
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: InteractionLayer(
                child: Semantics(
              label: 'Volume',
              child: SizedBox(
                height: 44,
                child: compact
                    ? _CompactSlider(
                        volume: volume, onChanged: player.setVolume)
                    : Slider(value: volume, onChanged: player.setVolume),
              ),
            )),
          ),
        ),
        if (!compact) ...[
          const SizedBox(width: AppSpacing.xs),
          ExcludeSemantics(
            child: SizedBox(
              width: 42,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text.rich(
                  TextSpan(text: '$percent', children: [
                    TextSpan(
                      text: ' %',
                      style: AppTypography.kicker(
                          size: 10,
                          letterSpacing: 0,
                          color: AppColors.textSecondary),
                    ),
                  ]),
                  style:
                      AppTypography.display(size: 21, weight: FontWeight.w900),
                ),
              ),
            ),
          ),
        ],
      ]);
    });
  }
}

/// Keep the mini-player track full width and float its percentage above
/// the dock, outside the mini-player's clipped Material.
class _CompactSlider extends StatefulWidget {
  const _CompactSlider({required this.volume, required this.onChanged});

  final double volume;
  final ValueChanged<double> onChanged;

  @override
  State<_CompactSlider> createState() => _CompactSliderState();
}

class _CompactSliderState extends State<_CompactSlider> {
  final _popup = OverlayPortalController();
  final _link = LayerLink();
  final _states = <WidgetState>{};

  void _update(WidgetState state, bool active) {
    if (active) {
      _states.add(state);
    } else {
      _states.remove(state);
    }
    if (_states.isEmpty) {
      _popup.hide();
    } else if (!_popup.isShowing) {
      _popup.show();
    }
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _popup,
      overlayChildBuilder: (context) => IgnorePointer(
        child: CompositedTransformFollower(
          link: _link,
          targetAnchor: Alignment.topRight,
          followerAnchor: Alignment.bottomRight,
          offset: const Offset(0, -12),
          showWhenUnlinked: false,
          child: Align(
            alignment: Alignment.bottomRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: ExcludeSemantics(
                child: Text('${(widget.volume * 100).round()}%',
                    style: AppTypography.display(size: 17)),
              ),
            ),
          ),
        ),
      ),
      child: CompositedTransformTarget(
        link: _link,
        child: MouseRegion(
          onEnter: (_) => _update(WidgetState.hovered, true),
          onExit: (_) => _update(WidgetState.hovered, false),
          child: Focus(
            canRequestFocus: false,
            onFocusChange: (focused) => _update(WidgetState.focused, focused),
            child: Slider(
              value: widget.volume,
              onChanged: widget.onChanged,
              onChangeStart: (_) => _update(WidgetState.dragged, true),
              onChangeEnd: (_) => _update(WidgetState.dragged, false),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paint the Shortwave signal as a continuous track, including the fraction
/// of the last lit bar. Slider still owns gestures, keyboard and semantics.
class _SignalBars extends SliderTrackShape with BaseSliderTrackShape {
  const _SignalBars({required this.compact});

  final bool compact;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    required TextDirection textDirection,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final track = getPreferredRect(
        parentBox: parentBox, offset: offset, sliderTheme: sliderTheme);
    if (track.isEmpty) return;
    final rtl = textDirection == TextDirection.rtl;
    final filled =
        rtl ? track.right - thumbCenter.dx : thumbCenter.dx - track.left;
    final count = compact ? 18 : 36;
    final step = track.width / count;
    final gap = math.min(step * .4, compact ? 2.0 : 2.4);
    final active = Paint()..color = sliderTheme.activeTrackColor!;
    final inactive = Paint()..color = sliderTheme.inactiveTrackColor!;
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(rtl ? track.right : track.left, track.center.dy);
    if (rtl) canvas.scale(-1, 1);
    canvas.skew(-.13, 0);
    for (var i = 0; i < count; i++) {
      final height = track.height * (.2 + .8 * i / (count - 1));
      final rect =
          Rect.fromLTWH(i * step + gap / 2, -height / 2, step - gap, height);
      final bar = RRect.fromRectAndRadius(rect, const Radius.circular(1));
      final fraction = filled / step - i;
      canvas.drawRRect(bar, fraction >= 1 ? active : inactive);
      if (fraction > 0 && fraction < 1) {
        canvas.save();
        canvas.clipRect(
            Rect.fromLTWH(rect.left, rect.top, rect.width * fraction, height));
        canvas.drawRRect(bar, active);
        canvas.restore();
      }
    }
    canvas.restore();
  }
}
