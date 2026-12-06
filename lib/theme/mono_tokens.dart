import 'dart:ui';
import 'package:flutter/material.dart';

MonoTokens tokens(BuildContext context) => Theme.of(context).extension<MonoTokens>()!;

/// Nullable accessor for tests or minimal harnesses that omit [MonoTokens].
MonoTokens? maybeTokens(BuildContext context) => Theme.of(context).extension<MonoTokens>();

/// M3E connected-group geometry for item [index] of a [count]-item group:
/// large radii on the group's outer corners, small radii between adjacent
/// items. Pair with `MonoTokens.groupGap` spacing for the hairline gaps.
BorderRadius groupItemRadii(BuildContext context, int index, int count) {
  final t = tokens(context);
  return BorderRadius.vertical(
    top: Radius.circular(index == 0 ? t.radiusLg : t.radiusXs),
    bottom: Radius.circular(index == count - 1 ? t.radiusLg : t.radiusXs),
  );
}

@immutable
class MonoTokens extends ThemeExtension<MonoTokens> {
  /// Effectively-stadium radius for pill shapes; the renderer proportionally
  /// clamps oversized RRect radii (same trick as FocusableButton).
  static const double radiusFull = 100;

  final double radiusSm;
  final double radiusMd;

  /// Outer corners of M3E grouped-list cards and connected button groups.
  final double radiusLg;

  /// Inner corners between adjacent items of an M3E group.
  final double radiusXs;

  /// Gap between adjacent items of an M3E group.
  final double groupGap;

  final double space;
  final Duration fast;
  final Duration normal;
  final Duration slow;

  /// M3E shape-morph duration (segment square→pill and friends).
  final Duration expressive;
  final Color bg;
  final Color surface;
  final Color outline;
  final Color text;
  final Color textMuted;

  /// Interactive and selected-state colour; equal to [text] on the built-in
  /// themes. Mirrors `colorScheme.primary`.
  final Color accent;

  bool get isDark => ThemeData.estimateBrightnessForColor(bg) == Brightness.dark;
  bool get isOled => bg == const Color(0xFF000000);

  Color get surfaceElevated =>
      isOled ? const Color(0xFF1B1C22) : Color.alphaBlend(text.withValues(alpha: isDark ? 0.06 : 0.045), surface);

  Color get outlineStrong => text.withValues(alpha: isDark ? 0.18 : 0.14);
  Color get accentSoft => accent.withValues(alpha: isDark ? 0.16 : 0.12);
  Color get accentBorder => accent.withValues(alpha: isDark ? 0.42 : 0.34);

  Color get glass => isOled ? const Color(0xCC0C0C0F) : surface.withValues(alpha: isDark ? 0.78 : 0.84);
  Color get glassStrong => isOled ? const Color(0xEB09090D) : surface.withValues(alpha: isDark ? 0.90 : 0.94);
  Color get glassBorder => isDark ? const Color(0x24FFFFFF) : const Color(0x1614171F);
  Color get dockBg =>
      isOled ? const Color(0xD9101014) : (isDark ? const Color(0xCC181B24) : const Color(0xDEFFFFFF));

  Color get liveRed => const Color(0xFFFF4D4F);
  Color get good => isDark ? const Color(0xFF4CD495) : const Color(0xFF18A96B);
  Color get warn => isDark ? const Color(0xFFFFB648) : const Color(0xFFD98200);
  Color get danger => isDark ? const Color(0xFFFF6262) : const Color(0xFFDF3B3B);
  Color get info => isDark ? const Color(0xFF5EB5FF) : const Color(0xFF1D7FE6);
  Color get badgeBg => const Color(0xBD0C0E12);

  const MonoTokens({
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXs,
    required this.groupGap,
    required this.space,
    required this.fast,
    required this.normal,
    required this.slow,
    required this.expressive,
    required this.bg,
    required this.surface,
    required this.outline,
    required this.text,
    required this.textMuted,
    required this.accent,
  });

  @override
  MonoTokens copyWith({
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXs,
    double? groupGap,
    double? space,
    Duration? fast,
    Duration? normal,
    Duration? slow,
    Duration? expressive,
    Color? bg,
    Color? surface,
    Color? outline,
    Color? text,
    Color? textMuted,
    Color? accent,
  }) => MonoTokens(
    radiusSm: radiusSm ?? this.radiusSm,
    radiusMd: radiusMd ?? this.radiusMd,
    radiusLg: radiusLg ?? this.radiusLg,
    radiusXs: radiusXs ?? this.radiusXs,
    groupGap: groupGap ?? this.groupGap,
    space: space ?? this.space,
    fast: fast ?? this.fast,
    normal: normal ?? this.normal,
    slow: slow ?? this.slow,
    expressive: expressive ?? this.expressive,
    bg: bg ?? this.bg,
    surface: surface ?? this.surface,
    outline: outline ?? this.outline,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    accent: accent ?? this.accent,
  );

  @override
  ThemeExtension<MonoTokens> lerp(covariant MonoTokens? other, double t) {
    if (other == null) return this;
    Color lerpC(Color a, Color b) => Color.lerp(a, b, t)!;
    Duration lerpD(Duration a, Duration b) =>
        Duration(milliseconds: lerpDouble(a.inMilliseconds.toDouble(), b.inMilliseconds.toDouble(), t)!.round());
    return MonoTokens(
      radiusSm: lerpDouble(radiusSm, other.radiusSm, t)!,
      radiusMd: lerpDouble(radiusMd, other.radiusMd, t)!,
      radiusLg: lerpDouble(radiusLg, other.radiusLg, t)!,
      radiusXs: lerpDouble(radiusXs, other.radiusXs, t)!,
      groupGap: lerpDouble(groupGap, other.groupGap, t)!,
      space: lerpDouble(space, other.space, t)!,
      fast: lerpD(fast, other.fast),
      normal: lerpD(normal, other.normal),
      slow: lerpD(slow, other.slow),
      expressive: lerpD(expressive, other.expressive),
      bg: lerpC(bg, other.bg),
      surface: lerpC(surface, other.surface),
      outline: lerpC(outline, other.outline),
      text: lerpC(text, other.text),
      textMuted: lerpC(textMuted, other.textMuted),
      accent: lerpC(accent, other.accent),
    );
  }
}
