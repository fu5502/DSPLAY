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
bool canUseDSPLAYAdmin({required AppSessionController? session, required DSPLAYSessionBinder? binder}) {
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

DSPLAYSessionBinder? maybeWatchDSPLAYBinder(BuildContext context) {
  try {
    return context.watch<DSPLAYSessionBinder?>();
  } on ProviderNotFoundException {
    return null;
  }
}

DSPLAYSessionBinder? maybeReadDSPLAYBinder(BuildContext context) {
  try {
    return context.read<DSPLAYSessionBinder?>();
  } on ProviderNotFoundException {
    return null;
  }
}

DSPLAYAdminService? resolveDSPLAYAdminService(BuildContext context, {bool watch = false}) {
  if (PlatformDetector.isTV()) return null;
  final binder = watch ? maybeWatchDSPLAYBinder(context) : maybeReadDSPLAYBinder(context);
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
