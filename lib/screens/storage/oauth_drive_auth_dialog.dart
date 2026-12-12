import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../library_cloud/cloud_api_client.dart';
import '../../storage/drivers/oauth_drive_grant.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../storage/storage_mount.dart';
import '../../utils/external_url.dart';
import '../../widgets/app_icon.dart';
import 'mount_form_widgets.dart';
import 'storage_visuals.dart';

typedef OAuthDriveUrlLauncher = Future<bool> Function(Uri url);

/// Test hook to intercept external browser launches in widget tests.
@visibleForTesting
OAuthDriveUrlLauncher? debugOAuthDriveUrlLauncher;

/// Opens a modal waiting dialog that starts an OAuth drive authorization flow,
/// opens the returned DSplay URL in the system browser, polls until completion,
/// and returns the authorized [OAuthDriveGrant] (or null if cancelled).
Future<OAuthDriveGrant?> showOAuthDriveAuthDialog(
  BuildContext context, {
  required CloudApiClient api,
  required OAuthDriveProvider provider,
  String? expectedAccountId,
}) {
  return showDialog<OAuthDriveGrant>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OAuthDriveAuthDialog(api: api, provider: provider, expectedAccountId: expectedAccountId),
  );
}

class _OAuthDriveAuthDialog extends StatefulWidget {
  const _OAuthDriveAuthDialog({required this.api, required this.provider, this.expectedAccountId});

  final CloudApiClient api;
  final OAuthDriveProvider provider;
  final String? expectedAccountId;

  @override
  State<_OAuthDriveAuthDialog> createState() => _OAuthDriveAuthDialogState();
}

class _OAuthDriveAuthDialogState extends State<_OAuthDriveAuthDialog> {
  static const Duration _pollInterval = Duration(seconds: 2);

  String? _loginId;
  Uri? _loginUrl;
  DateTime? _deadline;
  Timer? _pollTimer;
  Timer? _countdownTimer;
  bool _starting = true;
  bool _polling = false;
  bool _completed = false;
  bool _cancelled = false;
  bool _copied = false;
  int _generation = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _generation++;
    _stopTimers();
    _cleanupLoginSession();
    super.dispose();
  }

  void _stopTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void _cleanupLoginSession() {
    if (_completed || _cancelled) return;
    final id = _loginId;
    if (id == null) return;
    _cancelled = true;
    _loginId = null;
    unawaited(_discardLogin(widget.api, id));
  }

  static Future<void> _discardLogin(CloudApiClient api, String id) async {
    try {
      await api.deleteJson('/api/v1/drive/logins/$id');
    } on StateError {
      // Switching DSplay sessions closes the old API client.
    } on Exception {
      // Completed or expired sessions are already closed on the server.
    }
  }

  Future<void> _launchBrowser(Uri url) async {
    final launcher = debugOAuthDriveUrlLauncher ?? openExternalUrl;
    await launcher(url);
  }

  Future<void> _start() async {
    final prevId = _loginId;
    if (prevId != null && !_completed && !_cancelled) {
      _loginId = null;
      unawaited(_discardLogin(widget.api, prevId));
    }
    _stopTimers();
    final gen = ++_generation;
    setState(() {
      _starting = true;
      _polling = false;
      _completed = false;
      _cancelled = false;
      _copied = false;
      _loginId = null;
      _loginUrl = null;
      _deadline = null;
      _error = null;
    });

    try {
      final expected = widget.expectedAccountId;
      final flow = await widget.api.postJson(
        '/api/v1/drive/oauth/${widget.provider.id}/start',
        query: expected == null || expected.isEmpty ? null : {'account': expected},
      );
      final id = flow['id'] as String;
      if (!mounted || gen != _generation) {
        unawaited(_discardLogin(widget.api, id));
        return;
      }
      final url = Uri.parse(flow['url'] as String);
      final expiresIn = (flow['expires_in'] as num?)?.toInt() ?? 600;
      setState(() {
        _starting = false;
        _loginId = id;
        _loginUrl = url;
        _deadline = DateTime.now().add(Duration(seconds: expiresIn));
      });
      unawaited(_launchBrowser(url));
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || gen != _generation) return;
        final deadline = _deadline;
        if (deadline != null && DateTime.now().isAfter(deadline)) {
          _stopTimers();
          _cleanupLoginSession();
          setState(() => _error = '授权已过期，请点击下方重新验证。');
          return;
        }
        setState(() {});
      });
      _pollTimer = Timer.periodic(_pollInterval, (_) => unawaited(_poll(gen, id)));
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _starting = false;
        _error = formatDriveUiError(e);
      });
    }
  }

  Future<void> _poll(int gen, String id) async {
    if (_polling || _completed || _cancelled) return;
    final deadline = _deadline;
    if (deadline != null && DateTime.now().isAfter(deadline)) {
      _stopTimers();
      _cleanupLoginSession();
      if (mounted && gen == _generation) {
        setState(() => _error = '授权已过期，请点击下方重新验证。');
      }
      return;
    }
    _polling = true;
    try {
      final data = await widget.api.getJson('/api/v1/drive/logins/$id');
      if (!mounted || gen != _generation || _cancelled) return;
      switch (data['status']) {
        case 'complete':
          final rawGrant = data['grant'];
          final grant = rawGrant is Map ? OAuthDriveGrant.fromJson(rawGrant.cast<String, dynamic>()) : null;
          final fallbackSubject = data['account'] as String?;
          final subject = (grant != null && grant.subject.isNotEmpty) ? grant.subject : fallbackSubject;
          final expected = widget.expectedAccountId;
          if (grant == null || grant.accessToken.isEmpty || subject == null || subject.isEmpty) {
            throw StateError('授权结果缺少网盘凭证，请重试。');
          }
          final nowUnix = clock.now().millisecondsSinceEpoch ~/ 1000;
          final normalizedGrant = grant.copyWith(
            provider: grant.provider.isEmpty ? widget.provider.id : grant.provider,
            subject: subject,
            issuedAt: (grant.issuedAt <= 0 && grant.expiresAt > 0) ? nowUnix : grant.issuedAt,
          );
          if (expected != null && expected.isNotEmpty && subject != expected) {
            throw StateError('请选择原挂载绑定的网盘账号');
          }
          _completed = true;
          _loginId = null;
          _stopTimers();
          Navigator.of(context).pop(normalizedGrant);
        case 'denied':
          _failFlow(gen, '网盘授权已取消');
        case 'wrong_account':
          _failFlow(gen, '请选择原挂载绑定的网盘账号');
        case 'missing_config':
          _failFlow(gen, '请管理员补填夸克 AppID 和 SignKey 后重新授权');
        case 'failed':
          _failFlow(gen, '授权失败，请检查应用权限与回调设置');
      }
    } catch (e) {
      if (mounted && gen == _generation) {
        _failFlow(gen, formatDriveUiError(e));
      }
    } finally {
      _polling = false;
    }
  }

  void _failFlow(int gen, String message) {
    if (!mounted || gen != _generation) return;
    _stopTimers();
    _loginId = null;
    setState(() => _error = message);
  }

  Future<void> _copyLink() async {
    final url = _loginUrl;
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url.toString()));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  String _remainingText() {
    final deadline = _deadline;
    if (deadline == null) return '';
    final seconds = deadline.difference(DateTime.now()).inSeconds.clamp(0, 3600);
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _dismiss() {
    _cleanupLoginSession();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final reauth = widget.expectedAccountId != null && widget.expectedAccountId!.isNotEmpty;
    final url = _loginUrl;
    final error = _error;
    final remaining = _remainingText();

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _cleanupLoginSession();
      },
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
        contentPadding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
        title: Row(
          children: [
            StorageKindBadge(kind: StorageKind.oauthDrive, provider: widget.provider, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                reauth ? '重新授权${widget.provider.label}' : '授权登录${widget.provider.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error != null) ...[
                MountErrorBanner(message: error),
                const SizedBox(height: 12),
                Text('你可以点击下方「重新验证」再次发起浏览器授权。', style: theme.textTheme.bodySmall?.copyWith(color: colors.textMuted)),
              ] else if (_starting) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.text.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 12),
                        Expanded(child: Text('正在向 DSplay 服务器申请授权链接…', style: theme.textTheme.bodyMedium)),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.text.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 12),
                        Expanded(child: Text('正在等待浏览器完成验证…', style: theme.textTheme.titleSmall)),
                        if (remaining.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            remaining,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.textMuted,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '已在系统浏览器中打开授权页面，请完成登录并同意授权。完成后此窗口将自动关闭。',
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.textMuted),
                ),
                if (url != null) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FocusableButton(
                          onPressed: () => unawaited(_launchBrowser(url)),
                          child: OutlinedButton.icon(
                            onPressed: () => unawaited(_launchBrowser(url)),
                            icon: const AppIcon(Symbols.open_in_new_rounded, size: 18),
                            label: const Text('重新打开浏览器'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FocusableButton(
                        onPressed: () => unawaited(_copyLink()),
                        child: OutlinedButton.icon(
                          onPressed: () => unawaited(_copyLink()),
                          icon: AppIcon(_copied ? Symbols.check_rounded : Symbols.content_copy_rounded, size: 18),
                          label: Text(_copied ? '已复制' : '复制链接'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          FocusableButton(
            onPressed: _dismiss,
            child: TextButton(onPressed: _dismiss, child: Text(t.common.cancel)),
          ),
          if (error != null)
            FocusableButton(
              autofocus: true,
              useBackgroundFocus: true,
              onPressed: () => unawaited(_start()),
              child: FilledButton(onPressed: () => unawaited(_start()), child: const Text('重新验证')),
            ),
        ],
      ),
    );
  }
}
