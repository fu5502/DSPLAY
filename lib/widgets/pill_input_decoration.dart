import 'package:flutter/material.dart';

const pillInputRadius = BorderRadius.all(Radius.circular(100));

/// Brighter fill on focus so input focus is visible inside TV overscan.
InputDecoration pillInputDecoration(BuildContext context, {String? hintText, Widget? prefixIcon, Widget? suffixIcon}) {
  final scheme = Theme.of(context).colorScheme;
  final onSurface = scheme.onSurface;
  final unfocusedFill = onSurface.withValues(alpha: 0.08);
  final focusedFill = onSurface.withValues(alpha: 0.16);
  final enabledBorder = OutlineInputBorder(
    borderRadius: pillInputRadius,
    borderSide: BorderSide(color: scheme.outline),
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
    border: enabledBorder,
    enabledBorder: enabledBorder,
    focusedBorder: focusedBorder,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );
}
