import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../session/app_session_models.dart';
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
    return CircleAvatar(
      radius: radius,
      foregroundImage: url?.scheme == 'https' ? NetworkImage(url.toString()) : null,
      child: name.isEmpty
          ? AppIcon(Symbols.person_outline_rounded, size: radius * 1.25)
          : Text(
              name.characters.first.toUpperCase(),
              style: TextStyle(fontSize: radius, fontWeight: FontWeight.w600),
            ),
    );
  }
}
