/// Sizes use the actual player pane, which can be much narrower than the
/// window when listening alongside the archive.
class PlayerLayoutScale {
  const PlayerLayoutScale._(this.width, this.height);

  final double width;
  final double height;

  static PlayerLayoutScale forViewport(double width, double height) =>
      PlayerLayoutScale._(width, height);

  // Ease out of the compact layout as more vertical space becomes available.
  double _blend(double small, double large) =>
      small + (large - small) * ((height - 560) / 200).clamp(0.0, 1.0);

  double get metadataTopSpacing => _blend(4, 12);
  double get actionsTopSpacing => _blend(10, 20);
  double get timelineBottomSpacing => _blend(8, 20);
  double get transportGap => width < 360 ? 14 : 22;

  double posterHeight({required bool archive}) {
    final fraction = _blend(.28, archive ? .405 : .46);
    return (height * fraction).clamp(112.0, width.clamp(112.0, 440.0));
  }
}
