/// Sizes use the actual player pane, which can be much narrower than the
/// window when listening alongside the archive.
class PlayerLayoutScale {
  const PlayerLayoutScale._(this.width, this.height);

  final double width;
  final double height;

  static PlayerLayoutScale forViewport(double width, double height) =>
      PlayerLayoutScale._(width, height);

  bool get compact => height < 620;
  double get timelineBottomSpacing => compact ? 8 : 20;
  double get transportGap => width < 360 ? 14 : 22;

  double posterHeight({required bool archive}) {
    final fraction = compact ? .28 : (archive ? .405 : .46);
    return (height * fraction).clamp(112.0, width.clamp(112.0, 440.0));
  }
}
