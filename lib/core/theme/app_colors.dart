import 'package:flutter/material.dart';

/// TelaViva's visual system: midnight-blue surfaces, turquoise actions, and
/// restrained violet highlights.
abstract final class AppColors {
  /// TelaViva's midnight-blue canvas.
  static const ink = Color(0xFF080D18);

  /// Raised surfaces — cards, sheets, and navigation.
  static const soot = Color(0xFF111B2B);

  /// Lifted surface for hover and active states.
  static const soot2 = Color(0xFF19263A);

  /// Hairlines and borders.
  static const ash = Color(0xFF26364D);

  /// Primary text with a cool, high-contrast white.
  static const emulsion = Color(0xFFF2F7FF);

  /// Secondary text for supporting information.
  static const screen = Color(0xFFA7B8CE);

  /// Tertiary text and disabled states.
  static const screenDim = Color(0xFF657991);

  /// TelaViva's signature turquoise accent.
  static const lamp = Color(0xFF39D6C5);

  /// Secondary violet accent for secondary actions and highlights.
  static const filament = Color(0xFF9B8CFF);

  /// Success / "in your list".
  static const verdant = Color(0xFF62D995);

  /// Warm glow cast by the lamp, for rim lights and focus rings.
  static Color lampGlow(double opacity) => lamp.withValues(alpha: opacity);

  /// Dark overlay used to preserve contrast over backdrop artwork.
  static const backdropScrim = LinearGradient(
    colors: [
      Color(0xF0080D18),
      Color(0xA6080D18),
      Color(0x0D080D18),
    ],
    stops: [0, 0.52, 1],
  );

  /// Bottom fade so a backdrop dissolves into the page instead of stopping.
  static const backdropFade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x00080D18),
      Color(0x80080D18),
      Color(0xFF080D18),
    ],
    stops: [0.5, 0.84, 1],
  );

  /// Poster placeholder while artwork loads.
  static const posterPlaceholder = Color(0xFF142238);
}
