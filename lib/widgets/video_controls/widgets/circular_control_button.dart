import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:dsplay/widgets/app_icon.dart';

import '../../../services/device_performance.dart';
import '../player_skin.dart';

/// A circular semi-transparent button used in the mobile video controls.
///
/// Renders an [AppIcon] inside an [IconButton] on a translucent glass circle.
/// Disabled buttons grey out the icon.
class CircularControlButton extends StatelessWidget {
  final String semanticLabel;
  final IconData icon;
  final double iconSize;
  final VoidCallback? onPressed;

  const CircularControlButton({
    super.key,
    required this.semanticLabel,
    required this.icon,
    required this.iconSize,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;
    Widget button = DecoratedBox(
      decoration: BoxDecoration(
        color: PlayerSkin.circleBg,
        shape: BoxShape.circle,
        border: Border.all(color: PlayerSkin.circleBorder),
      ),
      child: Semantics(
        label: semanticLabel,
        button: true,
        enabled: isEnabled,
        onTap: onPressed,
        excludeSemantics: true,
        child: IconButton(
          icon: AppIcon(
            icon,
            fill: 1,
            color: isEnabled ? Colors.white : Colors.white.withValues(alpha: 0.3),
            size: iconSize,
          ),
          iconSize: iconSize,
          onPressed: onPressed,
        ),
      ),
    );

    if (!DevicePerformance.isReduced) {
      button = ClipOval(
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: button),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Color(0x5C000000), blurRadius: 20, offset: Offset(0, 6))],
      ),
      child: button,
    );
  }
}
