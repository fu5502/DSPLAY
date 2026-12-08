import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigation/navigation_tabs.dart';
import '../services/device_performance.dart';
import '../theme/mono_tokens.dart';
import 'app_icon.dart';

/// iOS 26 风格的统一 5 标签液态玻璃悬浮底栏（同心胶囊外框 + 滑动玻璃选框）。
class LiquidGlassTabBar extends StatefulWidget {
  final List<NavigationTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final NavigationTabId? longPressTabId;
  final VoidCallback? onLongPressTab;
  final bool showLabels;

  const LiquidGlassTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.longPressTabId,
    this.onLongPressTab,
    this.showLabels = true,
  });

  @override
  State<LiquidGlassTabBar> createState() => _LiquidGlassTabBarState();
}

class _LiquidGlassTabBarState extends State<LiquidGlassTabBar> {
  static const double _outerPadding = 4.0;

  double? _dragFraction;
  int? _lastScrubbedIndex;
  bool _isDragging = false;

  int get _clampedSelectedIndex {
    if (widget.tabs.isEmpty) return 0;
    return widget.selectedIndex.clamp(0, widget.tabs.length - 1);
  }

  double get _effectiveFraction {
    if (widget.tabs.isEmpty) return 0;
    return (_dragFraction ?? _clampedSelectedIndex.toDouble()).clamp(
      0.0,
      (widget.tabs.length - 1).toDouble(),
    );
  }

  int get _highlightedIndex {
    if (widget.tabs.isEmpty) return 0;
    return _effectiveFraction.round().clamp(0, widget.tabs.length - 1);
  }

  void _updateDragFromLocalX(double localX, double trackWidth, TextDirection direction) {
    final count = widget.tabs.length;
    if (count <= 0 || trackWidth <= 0) return;

    final itemWidth = trackWidth / count;
    final adjustedX = direction == TextDirection.rtl ? trackWidth - localX : localX;
    // 将手指中心点对齐到分段中心，避免边界处来回跳变
    final rawIndex = ((adjustedX - itemWidth / 2) / itemWidth).clamp(0.0, (count - 1).toDouble());
    final rounded = rawIndex.round().clamp(0, count - 1);

    if (_lastScrubbedIndex != rounded) {
      _lastScrubbedIndex = rounded;
      HapticFeedback.selectionClick();
    }

    setState(() {
      _dragFraction = rawIndex;
    });
  }

  void _finishDrag() {
    if (!_isDragging && _dragFraction == null) return;
    final targetIndex = _highlightedIndex;
    setState(() {
      _isDragging = false;
      _dragFraction = null;
      _lastScrubbedIndex = null;
    });
    if (targetIndex >= 0 && targetIndex < widget.tabs.length && targetIndex != widget.selectedIndex) {
      widget.onDestinationSelected(targetIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = widget.tabs;
    if (tabs.isEmpty) return const SizedBox.shrink();

    final tTokens = maybeTokens(context);
    final isDark = tTokens?.isDark ?? Theme.of(context).brightness == Brightness.dark;
    final isOled = tTokens?.isOled ?? false;
    final accentColor = tTokens?.accent ?? Theme.of(context).colorScheme.primary;
    final activeTextColor = tTokens?.text ?? (isDark ? Colors.white : const Color(0xFF14171F));
    final inactiveColor = tTokens?.textMuted ?? (isDark ? const Color(0xFFA0A5B1) : const Color(0xFF5D6270));

    final height = widget.showLabels ? 58.0 : 48.0;
    final outerRadius = height / 2;
    final innerHeight = height - _outerPadding * 2;
    final innerRadius = innerHeight / 2;

    final reducedBlur = DevicePerformance.isReduced;
    final outerGradientColors = isOled
        ? [
            Colors.black.withValues(alpha: reducedBlur ? 0.88 : 0.72),
            const Color(0xFF0E1016).withValues(alpha: reducedBlur ? 0.84 : 0.66),
          ]
        : isDark
        ? [
            const Color(0xFF1F2330).withValues(alpha: reducedBlur ? 0.90 : 0.72),
            const Color(0xFF151822).withValues(alpha: reducedBlur ? 0.86 : 0.66),
          ]
        : [
            Colors.white.withValues(alpha: reducedBlur ? 0.92 : 0.78),
            const Color(0xFFF3F5F9).withValues(alpha: reducedBlur ? 0.88 : 0.70),
          ];

    final outerBorderColor = isDark ? const Color(0x2BFFFFFF) : const Color(0x1C14171F);
    final shadowColor = Colors.black.withValues(alpha: isDark ? 0.42 : 0.12);

    final pillColors = isDark
        ? [
            Colors.white.withValues(alpha: 0.22),
            Colors.white.withValues(alpha: 0.11),
          ]
        : [
            Colors.white.withValues(alpha: 0.95),
            const Color(0xFFF5F7FB).withValues(alpha: 0.82),
          ];
    final pillBorderColor = isDark ? const Color(0x3DFFFFFF) : const Color(0x2414171F);

    final highlightedIndex = _highlightedIndex;
    final textDirection = Directionality.of(context);

    Widget barSurface = Container(
      height: height,
      padding: const EdgeInsets.all(_outerPadding),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(outerRadius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: outerGradientColors,
        ),
        border: Border.all(color: outerBorderColor, width: 1.0),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final trackWidth = constraints.maxWidth;
          final count = tabs.length;
          final itemWidth = trackWidth / count;
          final alignmentX = count <= 1 ? 0.0 : (_effectiveFraction / (count - 1)) * 2.0 - 1.0;
          final directionalAlignment = AlignmentDirectional(alignmentX, 0.0);

          final pillDecoration = Container(
            width: itemWidth,
            height: innerHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(innerRadius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: pillColors,
              ),
              border: Border.all(color: pillBorderColor, width: 0.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          );

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (details) {
              setState(() {
                _isDragging = true;
                _lastScrubbedIndex = _clampedSelectedIndex;
              });
              _updateDragFromLocalX(details.localPosition.dx, trackWidth, textDirection);
            },
            onHorizontalDragUpdate: (details) {
              _updateDragFromLocalX(details.localPosition.dx, trackWidth, textDirection);
            },
            onHorizontalDragEnd: (_) => _finishDrag(),
            onHorizontalDragCancel: _finishDrag,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedAlign(
                  alignment: directionalAlignment,
                  duration: _isDragging ? Duration.zero : const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  child: AnimatedScale(
                    key: const Key('liquid_glass_tab_indicator'),
                    scale: _isDragging ? 1.05 : 1.0,
                    duration: const Duration(milliseconds: 140),
                    curve: Curves.easeOutCubic,
                    child: pillDecoration,
                  ),
                ),
                Row(
                  children: List.generate(count, (index) {
                    final tab = tabs[index];
                    final isActive = index == highlightedIndex;
                    final iconColor = isActive ? accentColor : inactiveColor;
                    final labelColor = isActive ? activeTextColor : inactiveColor;
                    final isLongPressTarget = widget.longPressTabId != null && tab.id == widget.longPressTabId;

                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (index != widget.selectedIndex) {
                            HapticFeedback.selectionClick();
                          }
                          widget.onDestinationSelected(index);
                        },
                        onLongPress: isLongPressTarget ? widget.onLongPressTab : null,
                        child: Semantics(
                          button: true,
                          selected: isActive,
                          label: tab.getLabel(),
                          child: SizedBox(
                            height: innerHeight,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AppIcon(
                                  tab.icon,
                                  size: widget.showLabels ? 20 : 22,
                                  color: iconColor,
                                  fill: isActive ? 1.0 : 0.0,
                                ),
                                if (widget.showLabels) ...[
                                  const SizedBox(height: 2),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: Text(
                                      tab.getLabel(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        height: 1.1,
                                        fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                                        color: labelColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (!reducedBlur) {
      barSurface = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: barSurface,
      );
    }

    return DecoratedBox(
      key: const Key('liquid_glass_tab_bar'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(outerRadius),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(outerRadius),
        child: barSurface,
      ),
    );
  }
}
