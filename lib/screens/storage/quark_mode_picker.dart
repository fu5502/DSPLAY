import 'package:flutter/material.dart';

import '../../i18n/strings.g.dart';
import '../../storage/drivers/quark_storage_driver.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../theme/mono_tokens.dart';
import '../../widgets/expressive_button_group.dart';
import 'storage_visuals.dart';

class QuarkModePicker extends StatelessWidget {
  const QuarkModePicker({
    super.key,
    required this.mode,
    required this.onChanged,
    this.firstFocus,
    this.pcLabel,
    this.onSelectFn,
    this.fnSelected = false,
  });

  final QuarkMode? mode;
  final ValueChanged<QuarkMode>? onChanged;
  final FocusNode? firstFocus;
  final String? pcLabel;
  final VoidCallback? onSelectFn;
  final bool fnSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final selected = fnSelected ? OAuthDriveProvider.quarkFn.id : (mode?.name ?? QuarkMode.pc.name);
    final showFn = onSelectFn != null || fnSelected;
    final showPc = onChanged != null || !fnSelected;

    void select(String value) {
      if (value == selected) return;
      if (value == OAuthDriveProvider.quarkFn.id) {
        onSelectFn?.call();
      } else {
        onChanged?.call(QuarkMode.values.byName(value));
      }
    }

    final segments = <ButtonSegment<String>>[
      if (showFn)
        ButtonSegment<String>(
          value: OAuthDriveProvider.quarkFn.id,
          label: const Text('飞牛 FN 授权'),
          enabled: onSelectFn != null || fnSelected,
        ),
      if (showPc)
        ButtonSegment<String>(
          value: QuarkMode.pc.name,
          label: Text(pcLabel ?? t.storage.quarkModePc),
          enabled: onChanged != null || !fnSelected,
        ),
    ];

    final helperText = fnSelected ? '通过 DSplay 浏览器验证授权，本机加密保存并同步多端（推荐）' : '本机直连夸克桌面端扫码登录，支持离线与 PC 协议';

    final hasMonoTokens = theme.extension<MonoTokens>() != null;

    Widget pickerControl;
    if (segments.length <= 1) {
      pickerControl = DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.outline),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(child: segments.first.label!),
              Text('当前方式', style: theme.textTheme.labelSmall?.copyWith(color: colors.textMuted)),
            ],
          ),
        ),
      );
    } else if (hasMonoTokens) {
      pickerControl = ExpressiveButtonGroup<String>(
        segments: segments,
        selected: selected,
        onChanged: select,
        minHeight: 42,
      );
    } else {
      pickerControl = SegmentedButton<String>(
        segments: segments,
        selected: {selected},
        showSelectedIcon: false,
        onSelectionChanged: (values) {
          if (values.isNotEmpty) select(values.first);
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.storage.quarkMode, style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        if (firstFocus != null && segments.length <= 1)
          Focus(focusNode: firstFocus, canRequestFocus: false, child: pickerControl)
        else
          pickerControl,
        const SizedBox(height: 8),
        Text(helperText, style: theme.textTheme.bodySmall?.copyWith(color: colors.textMuted)),
      ],
    );
  }
}
