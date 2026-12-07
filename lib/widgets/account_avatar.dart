import 'package:flutter/material.dart';

import '../session/app_session_models.dart';

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.session, this.radius = 20});

  static const String defaultAvatarAsset = 'assets/default_user_avatar.png';
  static const Color defaultAvatarBackdrop = Color(0xFF0E1B33);

  final SelfHostedSession? session;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final account = session;
    final ref = account?.avatar?.trim();
    final image = ref == null || ref.isEmpty ? null : Uri.tryParse(ref);
    final url = image == null ? null : Uri.tryParse(account!.serverUrl)?.resolveUri(image);
    final hasRemoteAvatar = url?.scheme == 'https';

    return CircleAvatar(
      radius: radius,
      backgroundColor: defaultAvatarBackdrop,
      backgroundImage: const AssetImage(defaultAvatarAsset),
      foregroundImage: hasRemoteAvatar ? NetworkImage(url.toString()) : null,
      onForegroundImageError: hasRemoteAvatar ? (_, _) {} : null,
    );
  }
}
