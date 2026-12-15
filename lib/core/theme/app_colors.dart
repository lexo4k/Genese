import 'package:flutter/material.dart';

/// TelaViva cinematic palette: near-black cinema canvas, vivid premiere red,
/// and restrained champagne highlights.
abstract final class AppColors {
  static const ink = Color(0xFF080809);
  static const soot = Color(0xFF141416);
  static const soot2 = Color(0xFF202024);
  static const ash = Color(0xFF34343A);
  static const emulsion = Color(0xFFF8F7F5);
  static const screen = Color(0xFFBFC3C9);
  static const silver = Color(0xFFD5D9DF);
  static const screenDim = Color(0xFF77747A);
  static const lamp = Color(0xFFE50920);
  static const filament = Color(0xFFF2B95F);
  static const verdant = Color(0xFF62D995);

  static Color lampGlow(double opacity) => lamp.withValues(alpha: opacity);

  static const backdropScrim = LinearGradient(
    colors: [
      Color(0xF5080809),
      Color(0xB5080809),
      Color(0x1A080809),
    ],
    stops: [0, 0.55, 1],
  );

  static const backdropFade = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0x00080809),
      Color(0x99080809),
      Color(0xFF080809),
    ],
    stops: [0.42, 0.78, 1],
  );

  static const posterPlaceholder = Color(0xFF1B1B20);
}
