import 'package:material_ui/material_ui.dart';

/// Everything about the look that isn't a color: corners, margins and sizes.
/// Another look is another set of these numbers. The parts that would also need
/// their own layout are PlayerBar, MainNavigationBar, FlowSection, CoverPage
/// and the PlayerPortrait/PlayerLandscape pair.
@immutable
class Look extends ThemeExtension<Look> {
  /// Margin at the sides of a page
  final double margin;

  /// Corners
  final double tileRadius;
  final double cardRadius;
  final double groupRadius;
  final double coverRadius;
  final double sheetRadius;

  /// Width of a card in a row
  final double cardWidth;

  /// Cover in a list
  final double tileCover;

  const Look({
    required this.margin,
    required this.tileRadius,
    required this.cardRadius,
    required this.groupRadius,
    required this.coverRadius,
    required this.sheetRadius,
    required this.cardWidth,
    required this.tileCover,
  });

  static const Look cover = Look(
    margin: 20,
    tileRadius: 10,
    cardRadius: 14,
    groupRadius: 20,
    coverRadius: 24,
    sheetRadius: 28,
    cardWidth: 140,
    tileCover: 52,
  );

  @override
  Look copyWith() => this;

  @override
  Look lerp(covariant Look? other, double t) => t < .5 ? this : (other ?? this);
}

extension LookContext on BuildContext {
  Look get look => Theme.of(this).extension<Look>() ?? Look.cover;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get texts => Theme.of(this).textTheme;
}

RoundedSuperellipseBorder rounded(double radius) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius));
