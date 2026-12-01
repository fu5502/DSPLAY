import 'package:flutter/material.dart';

import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../storage/drivers/quark_storage_driver.dart';
import '../../utils/platform_detector.dart';

class QuarkModePicker extends StatelessWidget {
  const QuarkModePicker({super.key, required this.mode, required this.onChanged, this.firstFocus, this.pcLabel});

  final QuarkMode? mode;
  final ValueChanged<QuarkMode>? onChanged;
  final FocusNode? firstFocus;
  final String? pcLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isTv = PlatformDetector.isTV();
    void select(QuarkMode? value) {
      if (value != null && value != mode) onChanged?.call(value);
    }

    Widget option(QuarkMode value) {
      final focus = value == QuarkMode.supported.first ? firstFocus : null;
      final tile = RadioListTile<QuarkMode>(
        value: value,
        enabled: onChanged != null,
        focusNode: isTv ? null : focus,
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(switch (value) {
          QuarkMode.web => t.storage.quarkModeWeb,
          QuarkMode.pc => pcLabel ?? t.storage.quarkModePc,
          QuarkMode.tv => t.storage.quarkModeTv,
        }),
      );
      // A remote uses arrows to leave the group and Select to change the login.
      return isTv
          ? FocusableButton(focusNode: focus, onPressed: onChanged == null ? null : () => select(value), child: tile)
          : tile;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.storage.quarkMode, style: theme.textTheme.titleSmall),
        RadioGroup<QuarkMode>(
          groupValue: mode,
          onChanged: select,
          child: Column(children: [for (final value in QuarkMode.supported) option(value)]),
        ),
        Text(
          t.storage.quarkModeHelp,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
