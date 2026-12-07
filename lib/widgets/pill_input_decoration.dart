import 'package:flutter/material.dart';

import '../theme/mono_tokens.dart';

const pillInputRadius = BorderRadius.all(Radius.circular(100));

/// Brighter fill on focus in dark themes (visible inside TV overscan), and
/// crisp [ColorScheme.surface] fill in light themes so inputs never turn muddy gray.
InputDecoration pillInputDecoration(BuildContext context, {String? hintText, Widget? prefixIcon, Widget? suffixIcon}) {
  final scheme = Theme.of(context).colorScheme;
  final tTokens = maybeTokens(context);
  final isDark = scheme.brightness == Brightness.dark;
  final onSurface = scheme.onSurface;
  final unfocusedFill = isDark ? onSurface.withValues(alpha: 0.08) : scheme.surface;
  final focusedFill = isDark ? onSurface.withValues(alpha: 0.16) : scheme.surface;
  final unfocusedBorderColor = isDark ? scheme.outline : onSurface.withValues(alpha: 0.16);
  final mutedColor = tTokens?.textMuted ?? onSurface.withValues(alpha: 0.62);
  final enabledBorder = OutlineInputBorder(
    borderRadius: pillInputRadius,
    borderSide: BorderSide(color: unfocusedBorderColor),
  );
  final focusedBorder = OutlineInputBorder(
    borderRadius: pillInputRadius,
    borderSide: BorderSide(color: scheme.primary, width: 1.5),
  );
  return InputDecoration(
    hintText: hintText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.focused) ? focusedFill : unfocusedFill,
    ),
    hoverColor: onSurface.withValues(alpha: isDark ? 0.04 : 0.025),
    hintStyle: TextStyle(color: mutedColor),
    prefixIconColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.focused) ? scheme.primary : mutedColor,
    ),
    border: enabledBorder,
    enabledBorder: enabledBorder,
    focusedBorder: focusedBorder,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );
}
