import 'package:flutter/material.dart';
import 'package:dsplay/widgets/app_icon.dart';

import '../focus/focusable_chip_mixin.dart';
import '../focus/input_mode_tracker.dart';
import '../theme/mono_tokens.dart';
import '../utils/platform_detector.dart';
import 'focus_builders.dart';

/// A focusable filter chip that shows a color change when focused.
///
/// Unlike FocusableWrapper which uses scale + border, this widget
/// uses a background color change to indicate focus state.
class FocusableFilterChip extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool isActive;

  /// Optional external focus node for programmatic focus control.
  final FocusNode? focusNode;

  /// Called when the user presses DOWN from this chip.
  final VoidCallback? onNavigateDown;

  /// Called when the user presses UP from this chip.
  final VoidCallback? onNavigateUp;

  /// Called when the user presses LEFT from this chip.
  final VoidCallback? onNavigateLeft;

  /// Called when the user presses RIGHT from this chip.
  final VoidCallback? onNavigateRight;

  /// Called when the user presses BACK from this chip.
  final VoidCallback? onBack;

  const FocusableFilterChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isActive = false,
    this.focusNode,
    this.onNavigateDown,
    this.onNavigateUp,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onBack,
  });

  @override
  State<FocusableFilterChip> createState() => _FocusableFilterChipState();
}

class _FocusableFilterChipState extends State<FocusableFilterChip> with FocusableChipStateMixin<FocusableFilterChip> {
  bool _hovered = false;

  @override
  FocusNode? get widgetFocusNode => widget.focusNode;

  @override
  String get debugLabel => 'filter_chip_${widget.label}';

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    return handleChipKeyEvent(
      node,
      event,
      ChipKeyCallbacks(
        onSelect: widget.onPressed,
        onNavigateDown: widget.onNavigateDown,
        onNavigateUp: widget.onNavigateUp,
        onNavigateLeft: widget.onNavigateLeft,
        onNavigateRight: widget.onNavigateRight,
        onBack: widget.onBack,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = maybeTokens(context);
    final colorScheme = Theme.of(context).colorScheme;
    final accent = th?.accent ?? colorScheme.primary;
    // Only show focus effects during keyboard/d-pad navigation
    final showFocus = isFocused && InputModeTracker.isKeyboardMode(context);

    // Use primary color when focused, active accent tint when active, or surface color
    final backgroundColor = showFocus
        ? colorScheme.primary
        : (widget.isActive
              ? (th?.accentSoft ?? accent.withValues(alpha: 0.16))
              : (_hovered ? (th?.surfaceElevated ?? colorScheme.surfaceContainerHigh) : colorScheme.surfaceContainerHighest));
    final foregroundColor = showFocus
        ? colorScheme.onPrimary
        : (widget.isActive ? accent : (_hovered ? colorScheme.onSurface : colorScheme.onSurfaceVariant));

    final chip = FocusBuilders.buildFocusableChip(
      context: context,
      focusNode: focusNode,
      onKeyEvent: _handleKeyEvent,
      onTap: widget.onPressed,
      semanticLabel: widget.label,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      backgroundColor: backgroundColor,
      child: Row(
        mainAxisSize: .min,
        children: [
          AppIcon(icon, fill: 1, size: 16, color: foregroundColor),
          const SizedBox(width: 6),
          Text(widget.label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: foregroundColor)),
        ],
      ),
    );

    if (!PlatformDetector.isDesktopNonTv(context)) return chip;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: showFocus
                ? colorScheme.primary
                : (widget.isActive
                      ? (th?.accentBorder ?? accent.withValues(alpha: 0.4))
                      : (_hovered ? (th?.outlineStrong ?? colorScheme.outline) : Colors.transparent)),
          ),
        ),
        child: chip,
      ),
    );
  }

  IconData get icon => widget.icon;
}
