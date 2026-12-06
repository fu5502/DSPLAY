import 'package:flutter/material.dart';

/// Shared visual skin constants for video & live player overlays.
///
/// Over video the background picture is always dark regardless of the app theme,
/// so bright highlights use [playerAccent] (falling back to warm coral `#FF7E57`
/// when the active light/custom theme primary would be too dark over video).
class PlayerSkin {
  PlayerSkin._();

  static const Color coral = Color(0xFFFF7E57);
  static const Color liveRed = Color(0xFFFF4D4F);
  static const Color glassSurface = Color(0xE6141720);
  static const Color glassBorder = Color(0x28FFFFFF);
  static const Color circleBg = Color(0x8F101218);
  static const Color circleBorder = Color(0x30FFFFFF);
  static const Color pillBg = Color(0x22FFFFFF);
  static const Color pillBorder = Color(0x28FFFFFF);

  static Color accentOf(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    if (theme.brightness == Brightness.light || primary.computeLuminance() < 0.25) {
      return coral;
    }
    return primary;
  }
}
