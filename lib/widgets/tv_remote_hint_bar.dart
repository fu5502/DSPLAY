import 'package:flutter/material.dart';

import '../theme/mono_tokens.dart';

/// Non-interactive floating D-pad keycap hint strip for 10-foot TV navigation.
class TvRemoteHintBar extends StatelessWidget {
  const TvRemoteHintBar({super.key, this.extraHint});

  final String? extraHint;

  @override
  Widget build(BuildContext context) {
    final th = maybeTokens(context);
    final scheme = Theme.of(context).colorScheme;
    final muted = th?.textMuted ?? scheme.onSurfaceVariant;
    final capBg = th?.surfaceElevated ?? scheme.surfaceContainerHigh;
    final border = th?.outline ?? scheme.outlineVariant;

    Widget item(String keyLabel, String desc) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: capBg,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: border),
            ),
            child: Text(
              keyLabel,
              style: TextStyle(
                fontFamily: 'Consolas',
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: th?.text ?? scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            desc,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: muted),
          ),
        ],
      );
    }

    return IgnorePointer(
      child: ExcludeFocus(
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: th?.glassStrong ?? scheme.surface.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: th?.glassBorder ?? border),
              boxShadow: const [
                BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 4)),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  item('↑↓←→', '移动'),
                  const SizedBox(width: 12),
                  item('OK', '确认'),
                  const SizedBox(width: 12),
                  item('返回', '上一级'),
                  if (extraHint != null && extraHint!.isNotEmpty) ...[
                    Container(
                      width: 1,
                      height: 12,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: border,
                    ),
                    Text(
                      extraHint!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: th?.accent ?? scheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
