import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../exceptions/media_server_exceptions.dart';
import '../../i18n/strings.g.dart';
import '../../session/app_session_controller.dart';
import '../../dsplay/dsplay_admin_service.dart';
import '../../dsplay/dsplay_session_binder.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/desktop_top_bar.dart';

/// Shared access guard & provider helpers for PC/Mobile server-admin screens.
bool canUseDSplayAdmin({required AppSessionController? session, required DSplaySessionBinder? binder}) {
  return !PlatformDetector.isTV() &&
      (session?.isSelfHosted == true) &&
      (binder?.cloudSourceRepository != null || binder?.adminService != null);
}

AppSessionController? maybeWatchAppSession(BuildContext context) {
  try {
    return context.watch<AppSessionController?>();
  } on ProviderNotFoundException {
    return null;
  }
}

AppSessionController? maybeReadAppSession(BuildContext context) {
  try {
    return context.read<AppSessionController?>();
  } on ProviderNotFoundException {
    return null;
  }
}

DSplaySessionBinder? maybeWatchDSplayBinder(BuildContext context) {
  try {
    return context.watch<DSplaySessionBinder?>();
  } on ProviderNotFoundException {
    return null;
  }
}

DSplaySessionBinder? maybeReadDSplayBinder(BuildContext context) {
  try {
    return context.read<DSplaySessionBinder?>();
  } on ProviderNotFoundException {
    return null;
  }
}

DSplayAdminService? resolveDSplayAdminService(BuildContext context, {bool watch = false}) {
  if (PlatformDetector.isTV()) return null;
  final binder = watch ? maybeWatchDSplayBinder(context) : maybeReadDSplayBinder(context);
  return binder?.adminService;
}

String dsplayAdminErrorText(Object error) {
  if (error is MediaServerHttpException) return error.message;
  if (error is MediaServerAuthException) return error.message;
  return '$error';
}

Widget buildTvAdminBlockedScaffold(BuildContext context, String title) {
  return Scaffold(
    appBar: DesktopTopBarScope.isActive(context) ? null : AppBar(title: Text(title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppIcon(Symbols.desktop_windows_rounded, size: 48),
              const SizedBox(height: 16),
              Text(t.serverAdmin.tvAdminUnsupported, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    ),
  );
}
