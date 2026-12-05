import 'package:flutter/material.dart';

/// TelaViva runs on a projection-booth palette: a cool screen in front of you,
/// a warm tungsten lamp behind you. Everything else is the dark of the room.
abstract final class AppColors {
  /// TelaViva's midnight-blue canvas.
  static const ink = Color(0xFF080D18);

  /// Raised surfaces — cards, sheets, and navigation.
  static const soot = Color(0xFF111B2B);

  /// Lifted surface for hover and active states.
  static const soot2 = Color(0xFF19263A);

  /// Hairlines and borders.
  static const ash = Color(0xFF26364D);

  /// Primary text — warm white, like exposed film emulsion.
  static const emulsion = Color(0xFFF2F7FF);

  /// Secondary text — the cool silver of a lit screen.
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

  /// The vignette that falls across every backdrop image.
  static const backdropScrim = LinearGradient(
    colors: [
      Color(0xF00A0B0D),
      Color(0xA60A0B0D),
      Color(0x0D0A0B0D),
    ],
    stops: [0, 0.52, 1],
  );

  /// Bottom fade so a backdrop dissolves into the page instead of stopping.
  static const backdropFade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x000A0B0D),
      Color(0x800A0B0D),
      Color(0xFF0A0B0D),
    ],
    stops: [0.5, 0.84, 1],
  );

  /// Poster placeholder while artwork loads.
  static const posterPlaceholder = Color(0xFF142238);
}
