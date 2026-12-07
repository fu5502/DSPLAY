import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../session/app_session_models.dart';
import '../theme/mono_tokens.dart';
import '../utils/initials_palette.dart';
import 'app_icon.dart';

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.session, this.radius = 20});

  final SelfHostedSession? session;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final account = session;
    final ref = account?.avatar?.trim();
    final image = ref == null || ref.isEmpty ? null : Uri.tryParse(ref);
    final url = image == null ? null : Uri.tryParse(account!.serverUrl)?.resolveUri(image);
    final nickname = account?.nickname?.trim();
    final name = nickname?.isNotEmpty == true ? nickname! : account?.username.trim() ?? '';
    final theme = Theme.of(context);
    final th = maybeTokens(context);
    final colorSeed = (account?.username.trim().isNotEmpty == true) ? account!.username.trim() : name;

    return CircleAvatar(
      radius: radius,
      backgroundColor: name.isEmpty
          ? (th?.surfaceElevated ?? theme.colorScheme.surfaceContainerHighest)
          : colorForName(colorSeed, theme),
      foregroundColor: name.isEmpty ? (th?.textMuted ?? theme.colorScheme.onSurfaceVariant) : Colors.white,
      foregroundImage: url?.scheme == 'https' ? NetworkImage(url.toString()) : null,
      child: name.isEmpty
          ? AppIcon(Symbols.person_outline_rounded, size: radius * 1.15)
          : Text(
              initialOf(name),
              style: TextStyle(fontSize: radius * 0.92, fontWeight: FontWeight.w700, color: Colors.white),
            ),
    );
  }
}
