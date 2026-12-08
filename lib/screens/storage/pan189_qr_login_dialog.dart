import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../storage/drivers/oauth_drive_grant.dart';
import '../../storage/drivers/pan189_api.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../storage/storage_driver.dart';
import '../../storage/storage_mount.dart';
import '../../widgets/app_icon.dart';
import 'mount_form_widgets.dart';
import 'storage_visuals.dart';

typedef Pan189QrLoginLauncher = Future<OAuthDriveGrant?> Function(BuildContext context, {String? expectedAccountId});

/// Test hook to intercept 天翼云盘 QR login dialogs in widget tests.
@visibleForTesting
Pan189QrLoginLauncher? debugPan189QrLoginOverride;

/// Opens a desktop QR code login dialog for 天翼云盘 (`189`) and returns the
/// authorized [OAuthDriveGrant] once scanned & confirmed (or null if cancelled).
Future<OAuthDriveGrant?> showPan189QrLoginDialog(BuildContext context, {String? expectedAccountId}) {
  final override = debugPan189QrLoginOverride;
  if (override != null) {
    return override(context, expectedAccountId: expectedAccountId);
  }
  return showDialog<OAuthDriveGrant>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Pan189QrLoginDialog(expectedAccountId: expectedAccountId),
  );
}

class _Pan189QrLoginDialog extends StatefulWidget {
  const _Pan189QrLoginDialog({this.expectedAccountId});

  final String? expectedAccountId;

  @override
  State<_Pan189QrLoginDialog> createState() => _Pan189QrLoginDialogState();
}

class _Pan189QrLoginDialogState extends State<_Pan189QrLoginDialog> {
  static const Duration _pollInterval = Duration(seconds: 2);
  static const double _qrSize = 220;

  final Pan189QrLogin _login = Pan189QrLogin();
  Pan189QrTicket? _ticket;
  Pan189QrStatus _status = Pan189QrStatus.pending;
  bool _expired = false;
  bool _polling = false;
  bool _starting = true;
  String? _error;
  Timer? _timer;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    _login.close();
    super.dispose();
  }

  Future<void> _start() async {
    _timer?.cancel();
    final gen = ++_generation;
    setState(() {
      _starting = true;
      _ticket = null;
      _status = Pan189QrStatus.pending;
      _expired = false;
      _error = null;
    });
    try {
      final ticket = await _login.start();
      if (!mounted || gen != _generation) return;
      setState(() {
        _starting = false;
        _ticket = ticket;
      });
      _timer = Timer.periodic(_pollInterval, (_) => unawaited(_poll(gen, ticket)));
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _starting = false;
        _error = formatDriveUiError(e);
      });
    }
  }

  Future<void> _poll(int gen, Pan189QrTicket ticket) async {
    if (_polling || !mounted || gen != _generation || _ticket != ticket) return;
    _polling = true;
    try {
      final result = await _login.poll(ticket);
      if (!mounted || gen != _generation || _ticket != ticket) return;
      switch (result.status) {
        case Pan189QrStatus.pending:
        case Pan189QrStatus.scanned:
          if (_status != result.status) {
            setState(() => _status = result.status);
          }
        case Pan189QrStatus.expired:
          _timer?.cancel();
          setState(() {
            _status = Pan189QrStatus.expired;
            _expired = true;
          });
        case Pan189QrStatus.authenticated:
          _timer?.cancel();
          final grant = result.grant;
          if (grant == null || grant.accessToken.isEmpty) {
            throw const StorageException(StorageErrorKind.other, '天翼云盘未返回有效的授权凭据');
          }
          final expected = widget.expectedAccountId?.trim() ?? '';
          if (expected.isNotEmpty && grant.subject != expected) {
            throw const StorageException(StorageErrorKind.unauthorized, '请选择原挂载绑定的网盘账号');
          }
          Navigator.of(context).pop(grant);
      }
    } on StorageException catch (e) {
      if (e.kind != StorageErrorKind.network && mounted && gen == _generation && _ticket == ticket) {
        _timer?.cancel();
        setState(() => _error = e.message);
      }
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final ticket = _ticket;
    final error = _error;
    final stale = _expired || error != null;
    final reauth = widget.expectedAccountId != null && widget.expectedAccountId!.isNotEmpty;

    final Widget code;
    if (_starting || (ticket == null && error == null)) {
      code = const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [CircularProgressIndicator(), SizedBox(height: 16), Text('正在生成天翼云盘登录二维码…')],
      );
    } else if (ticket == null) {
      code = Center(child: AppIcon(Symbols.qr_code_2_rounded, size: 64, color: colors.textMuted));
    } else {
      code = Opacity(
        opacity: stale ? 0.15 : 1,
        child: QrImageView(data: ticket.uuid, size: _qrSize, version: QrVersions.auto, backgroundColor: Colors.white),
      );
    }

    final String statusText;
    if (error != null) {
      statusText = error;
    } else if (_expired) {
      statusText = '二维码已过期，请点击下方按钮重新生成。';
    } else if (_status == Pan189QrStatus.scanned) {
      statusText = '已扫码，请在天翼云盘手机 App 上点击确认登录。';
    } else {
      statusText = '请使用天翼云盘手机 App 扫描上方二维码登录。';
    }

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
      contentPadding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
      title: Row(
        children: [
          const StorageKindBadge(kind: StorageKind.oauthDrive, provider: OAuthDriveProvider.pan189, size: 40),
          const SizedBox(width: 12),
          Expanded(child: Text(reauth ? '重新扫码授权天翼云盘' : '扫码登录天翼云盘', maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: _qrSize,
                  child: Center(child: code),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (error != null)
              MountErrorBanner(message: statusText)
            else
              Text(
                statusText,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _status == Pan189QrStatus.scanned ? theme.colorScheme.primary : null,
                ),
              ),
          ],
        ),
      ),
      actions: [
        FocusableButton(
          onPressed: () => Navigator.of(context).pop(),
          child: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(t.common.cancel)),
        ),
        if (stale)
          FocusableButton(
            autofocus: true,
            useBackgroundFocus: true,
            onPressed: _start,
            child: FilledButton(onPressed: _start, child: const Text('刷新二维码')),
          ),
      ],
    );
  }
}
