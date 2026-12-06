import 'dart:ui';

import 'package:flutter/material.dart';

import '../services/device_performance.dart';
import 'mono_tokens.dart';

/// Frosted glass container gated by [DevicePerformance.isReduced].
class V3GlassBox extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final BorderRadius? customBorderRadius;
  final double blurSigma;
  final Color? color;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final List<BoxShadow>? shadows;

  const V3GlassBox({
    super.key,
    required this.child,
    this.borderRadius = 20,
    this.customBorderRadius,
    this.blurSigma = 20,
    this.color,
    this.borderColor,
    this.padding,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final t = maybeTokens(context);
    final scheme = Theme.of(context).colorScheme;
    final resolvedRadius = customBorderRadius ?? BorderRadius.circular(borderRadius);
    final resolvedColor = color ?? t?.glassStrong ?? scheme.surface.withValues(alpha: 0.92);
    final resolvedBorder = borderColor ?? t?.glassBorder ?? scheme.outlineVariant.withValues(alpha: 0.25);

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        color: resolvedColor,
        borderRadius: resolvedRadius,
        border: Border.all(color: resolvedBorder, width: 1),
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );

    if (!DevicePerformance.isReduced && blurSigma > 0) {
      content = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: content,
      );
    }

    content = ClipRRect(borderRadius: resolvedRadius, child: content);

    if (shadows != null && shadows!.isNotEmpty) {
      content = DecoratedBox(
        decoration: BoxDecoration(borderRadius: resolvedRadius, boxShadow: shadows),
        child: content,
      );
    }

    return content;
  }
}

/// Compact pill status badge with an optional static glowing indicator dot.
class V3StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool showDot;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  const V3StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.backgroundColor,
    this.borderColor,
    this.showDot = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor ?? color.withValues(alpha: 0.36), width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 6, spreadRadius: 0.5)],
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w700, height: 1.1),
          ),
        ],
      ),
    );
  }
}

/// Non-animated warm ambient radial glow backdrop for auth, empty states, and profile headers.
class V3AmbientGlow extends StatelessWidget {
  final Color? color;
  final Alignment alignment;
  final double radius;
  final double opacity;

  const V3AmbientGlow({
    super.key,
    this.color,
    this.alignment = Alignment.topCenter,
    this.radius = 0.85,
    this.opacity = 0.16,
  });

  @override
  Widget build(BuildContext context) {
    final accent = color ?? maybeTokens(context)?.accent ?? Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: alignment,
            radius: radius,
            colors: [accent.withValues(alpha: opacity), accent.withValues(alpha: 0)],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
