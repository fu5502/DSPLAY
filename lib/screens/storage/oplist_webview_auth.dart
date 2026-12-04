import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart' as wf;

import '../../focus/focusable_button.dart';
import '../../i18n/strings.g.dart';
import '../../storage/drivers/oauth_drive_grant.dart';
import '../../storage/drivers/oplist_oauth.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../storage/storage_mount.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import 'mount_form_widgets.dart';
import 'storage_visuals.dart';

typedef OplistWebViewAuthRunner =
    Future<OAuthDriveGrant?> Function(
      BuildContext context, {
      required OAuthDriveProvider provider,
      String? expectedAccountId,
      bool forceFreshSession,
    });

/// Test hook to intercept OpenList WebView authorization in widget tests.
@visibleForTesting
OplistWebViewAuthRunner? debugOplistWebViewAuthRunner;

/// Whether the current platform/form-factor supports OpenList WebView OAuth.
///
/// Linux and TV builds are intentionally excluded.
bool supportsOplistWebViewAuth(TargetPlatform platform) {
  if (kIsWeb || PlatformDetector.isTV()) return false;
  return switch (platform) {
    TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.android || TargetPlatform.iOS => true,
    TargetPlatform.linux || TargetPlatform.fuchsia => false,
  };
}

/// Whether [provider] on [platform] should use the OpenList WebView OAuth flow.
bool shouldUseOplistWebViewAuth(OAuthDriveProvider provider, TargetPlatform platform) {
  if (oplistSpecFor(provider) == null) return false;
  if (debugOplistWebViewAuthRunner != null) return true;
  return supportsOplistWebViewAuth(platform);
}

/// Opens a desktop native WebView window (`desktop_webview_window`) or an in-app
/// mobile WebView route (`webview_flutter`) to authorize via `api.oplist.org`.
Future<OAuthDriveGrant?> showOplistWebViewAuth(
  BuildContext context, {
  required OAuthDriveProvider provider,
  String? expectedAccountId,
  bool forceFreshSession = false,
}) {
  final runner = debugOplistWebViewAuthRunner;
  if (runner != null) {
    return runner(
      context,
      provider: provider,
      expectedAccountId: expectedAccountId,
      forceFreshSession: forceFreshSession,
    );
  }
  final spec = oplistSpecFor(provider);
  if (spec == null) {
    throw UnsupportedError('OpenList WebView 暂不支持 ${provider.label}');
  }
  final platform = Theme.of(context).platform;
  return switch (platform) {
    TargetPlatform.windows || TargetPlatform.macOS => showDialog<OAuthDriveGrant>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DesktopOplistAuthDialog(
        spec: spec,
        expectedAccountId: expectedAccountId,
        forceFreshSession: forceFreshSession,
      ),
    ),
    TargetPlatform.android || TargetPlatform.iOS => Navigator.of(context).push<OAuthDriveGrant>(
      MaterialPageRoute<OAuthDriveGrant>(
        settings: RouteSettings(name: '/mounts/oplist-auth/${provider.id}'),
        builder: (_) => _OplistMobileWebViewPage(
          spec: spec,
          expectedAccountId: expectedAccountId,
          forceFreshSession: forceFreshSession,
        ),
      ),
    ),
    TargetPlatform.linux || TargetPlatform.fuchsia => throw UnsupportedError('当前平台不支持内置 WebView 授权'),
  };
}

Future<OAuthDriveGrant> _completeOplistCallback({
  required String fragment,
  required OplistProviderSpec spec,
  required String origin,
  required String? expectedAccountId,
}) async {
  final payload = parseOplistCallbackFragment(fragment);
  final client = createOplistHttpClient();
  try {
    final grant = switch (spec.provider) {
      OAuthDriveProvider.aliyun => await fetchAliyunIdentityAndBuildGrant(
        httpClient: client,
        tokens: payload,
        origin: origin,
        driverTxt: spec.driverTxt,
      ),
      _ => throw UnsupportedError('OpenList 暂未实现 ${spec.provider.label} 身份校验'),
    };
    final expected = expectedAccountId?.trim() ?? '';
    if (expected.isNotEmpty && grant.subject != expected) {
      throw StateError('请选择原挂载绑定的网盘账号');
    }
    return grant;
  } finally {
    client.close();
  }
}

class _DesktopOplistAuthDialog extends StatefulWidget {
  const _DesktopOplistAuthDialog({required this.spec, this.expectedAccountId, this.forceFreshSession = false});

  final OplistProviderSpec spec;
  final String? expectedAccountId;
  final bool forceFreshSession;

  @override
  State<_DesktopOplistAuthDialog> createState() => _DesktopOplistAuthDialogState();
}

class _DesktopOplistAuthDialogState extends State<_DesktopOplistAuthDialog> {
  Webview? _webview;
  VoidCallback? _navListener;
  bool _opening = true;
  bool _verifying = false;
  bool _completed = false;
  bool _disposed = false;
  bool _closingProgrammatically = false;
  int _generation = 0;
  String? _error;

  String get _origin => widget.spec.defaultOrigin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && mounted) {
        unawaited(_start(clearSession: widget.forceFreshSession));
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_closeWebview());
    super.dispose();
  }

  Future<String> _resolveUserDataFolder() async {
    try {
      final supportDir = await getApplicationSupportDirectory();
      return p.join(supportDir.path, 'WebView2', 'oplist_auth');
    } catch (_) {
      return p.join(Directory.systemTemp.path, 'ttplay_webview2_oplist_auth');
    }
  }

  Future<void> _closeWebview() async {
    final webview = _webview;
    final listener = _navListener;
    _webview = null;
    _navListener = null;
    if (webview == null) return;
    _closingProgrammatically = true;
    if (listener != null) {
      try {
        webview.navigationState.removeListener(listener);
      } catch (_) {}
    }
    try {
      await webview.close();
    } catch (_) {
    } finally {
      _closingProgrammatically = false;
    }
  }

  Future<void> _start({required bool clearSession}) async {
    final brightness = mounted ? Theme.of(context).brightness : Brightness.dark;
    await _closeWebview();
    if (_disposed || !mounted) return;
    final gen = ++_generation;

    setState(() {
      _opening = true;
      _verifying = false;
      _completed = false;
      _error = null;
    });

    try {
      final available = await WebviewWindow.isWebviewAvailable();
      if (_disposed || !mounted || gen != _generation) return;
      if (!available) {
        setState(() {
          _opening = false;
          _error = '当前系统未安装 Microsoft Edge WebView2 运行时，无法打开内置授权窗口。';
        });
        return;
      }

      final userDataFolder = await _resolveUserDataFolder();
      if (_disposed || !mounted || gen != _generation) return;

      if (clearSession) {
        await WebviewWindow.clearAll(windows: WindowsWebviewOptions(userDataFolder: userDataFolder));
        if (_disposed || !mounted || gen != _generation) return;
      }

      final webview = await WebviewWindow.create(
        configuration: CreateConfiguration(
          windowWidth: 960,
          windowHeight: 720,
          title: '授权登录${widget.spec.provider.label}',
          brightness: brightness,
          titleBar: const TitleBarOptions(showNavigation: true, showReload: true, showTitle: true, showHost: true),
          windows: WindowsWebviewOptions(userDataFolder: userDataFolder),
        ),
      );

      if (_disposed || !mounted || gen != _generation) {
        try {
          await webview.close();
        } catch (_) {}
        return;
      }

      _webview = webview;
      var handledCallback = false;

      void onFragmentCaptured(String fragment) {
        if (handledCallback || _disposed || !mounted || gen != _generation) return;
        handledCallback = true;
        unawaited(_handleCallback(gen, fragment));
      }

      void onErrorReported(String message) {
        if (handledCallback || _disposed || !mounted || gen != _generation) return;
        handledCallback = true;
        unawaited(_failAndCloseWebview(gen, message));
      }

      webview.addJavaScriptMessageHandler('oplist_callback', (message) {
        if (message.origin != _origin) return;
        final data = message.data;
        if (data is String && data.trim().isNotEmpty) {
          onFragmentCaptured(data);
        }
      });

      webview.addJavaScriptMessageHandler('oplist_error', (message) {
        if (message.origin != _origin) return;
        final data = message.data;
        if (data is String && data.trim().isNotEmpty) {
          onErrorReported(data.trim());
        }
      });

      await webview.setOnUrlRequestCallback((url) {
        final fragment = tryExtractOplistCallbackFragment(url, _origin);
        if (fragment != null) {
          onFragmentCaptured(fragment);
          return false;
        }
        return true;
      });

      void navListener() {
        final currentUrl = webview.navigationState.value.url;
        if (currentUrl == null) return;
        final fragment = tryExtractOplistCallbackFragment(currentUrl, _origin);
        if (fragment != null) {
          onFragmentCaptured(fragment);
        }
      }

      _navListener = navListener;
      webview.navigationState.addListener(navListener);

      unawaited(
        webview.onClose.then((_) {
          if (_disposed || !mounted || gen != _generation) return;
          if (!identical(_webview, webview)) return;
          if (_closingProgrammatically || handledCallback || _verifying || _completed) return;
          _webview = null;
          _navListener = null;
          Navigator.of(context).pop();
        }),
      );

      await webview.addScriptToExecuteOnDocumentCreated(buildOplistDesktopInitScript(_origin, widget.spec));
      if (_disposed || !mounted || gen != _generation) return;

      await webview.launch(buildOplistBootstrapUri(_origin).toString());
      if (_disposed || !mounted || gen != _generation) return;

      setState(() => _opening = false);
    } catch (e) {
      if (_disposed || !mounted || gen != _generation) return;
      await _closeWebview();
      if (!mounted || gen != _generation) return;
      setState(() {
        _opening = false;
        _verifying = false;
        _error = formatDriveUiError(e);
      });
    }
  }

  Future<void> _failAndCloseWebview(int gen, String message) async {
    await _closeWebview();
    if (_disposed || !mounted || gen != _generation) return;
    setState(() {
      _opening = false;
      _verifying = false;
      _error = message;
    });
  }

  Future<void> _handleCallback(int gen, String fragment) async {
    await _closeWebview();
    if (_disposed || !mounted || gen != _generation) return;
    setState(() {
      _opening = false;
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeOplistCallback(
        fragment: fragment,
        spec: widget.spec,
        origin: _origin,
        expectedAccountId: widget.expectedAccountId,
      );
      if (_disposed || !mounted || gen != _generation) return;
      _completed = true;
      Navigator.of(context).pop(grant);
    } catch (e) {
      if (_disposed || !mounted || gen != _generation) return;
      setState(() {
        _verifying = false;
        _error = formatDriveUiError(e);
      });
    }
  }

  void _dismiss() {
    _generation++;
    unawaited(_closeWebview());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = storageThemeColors(context);
    final reauth = widget.expectedAccountId != null && widget.expectedAccountId!.isNotEmpty;
    final error = _error;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _generation++;
          unawaited(_closeWebview());
        }
      },
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 10),
        contentPadding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
        title: Row(
          children: [
            StorageKindBadge(kind: StorageKind.oauthDrive, provider: widget.spec.provider, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                reauth ? '重新授权${widget.spec.provider.label}' : '授权登录${widget.spec.provider.label}',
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
                Text('你可以点击「重试」或「清除登录态重试」重新发起授权。', style: theme.textTheme.bodySmall?.copyWith(color: colors.textMuted)),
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
                        Expanded(
                          child: Text(
                            _verifying
                                ? '正在验证${widget.spec.provider.label}账号信息…'
                                : _opening
                                ? '正在打开授权窗口…'
                                : '请在弹出的授权窗口中完成登录与授权…',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _verifying ? '已收到授权凭据，正在读取网盘账号及空间信息。' : '完成授权后窗口将自动关闭并返回当前页面；如需切换账号可点击下方「清除登录态重试」。',
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.textMuted),
                ),
              ],
            ],
          ),
        ),
        actions: [
          FocusableButton(
            onPressed: _dismiss,
            child: TextButton(onPressed: _dismiss, child: Text(t.common.cancel)),
          ),
          if (!_verifying)
            FocusableButton(
              onPressed: () => unawaited(_start(clearSession: true)),
              child: OutlinedButton(
                onPressed: () => unawaited(_start(clearSession: true)),
                child: const Text('清除登录态重试'),
              ),
            ),
          if (error != null)
            FocusableButton(
              autofocus: true,
              useBackgroundFocus: true,
              onPressed: () => unawaited(_start(clearSession: false)),
              child: FilledButton(onPressed: () => unawaited(_start(clearSession: false)), child: const Text('重试')),
            ),
        ],
      ),
    );
  }
}

class _OplistMobileWebViewPage extends StatefulWidget {
  const _OplistMobileWebViewPage({required this.spec, this.expectedAccountId, this.forceFreshSession = false});

  final OplistProviderSpec spec;
  final String? expectedAccountId;
  final bool forceFreshSession;

  @override
  State<_OplistMobileWebViewPage> createState() => _OplistMobileWebViewPageState();
}

class _OplistMobileWebViewPageState extends State<_OplistMobileWebViewPage> {
  late final wf.WebViewController _controller;
  int _progress = 0;
  bool _verifying = false;
  bool _handledCallback = false;
  bool _initialized = false;
  String? _error;

  String get _origin => widget.spec.defaultOrigin;

  @override
  void initState() {
    super.initState();
    _controller = wf.WebViewController()
      ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('TtplayOplist', onMessageReceived: _onJsMessage)
      ..setNavigationDelegate(
        wf.NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onNavigationRequest: (request) {
            if (request.isMainFrame && _tryCaptureUrl(request.url)) {
              return wf.NavigationDecision.prevent;
            }
            return wf.NavigationDecision.navigate;
          },
          onPageStarted: _tryCaptureUrl,
          onUrlChange: (change) {
            final url = change.url;
            if (url != null) _tryCaptureUrl(url);
          },
          onPageFinished: _onPageFinished,
          onWebResourceError: (error) {
            if (error.isForMainFrame != true || _handledCallback || !mounted) return;
            setState(() => _error = '页面加载失败: ${error.description}');
          },
        ),
      );
    unawaited(_loadStartPage(clearCookies: widget.forceFreshSession));
  }

  Future<void> _loadStartPage({required bool clearCookies}) async {
    if (!mounted) return;
    setState(() {
      _handledCallback = false;
      _verifying = false;
      _error = null;
      _progress = 0;
    });
    if (clearCookies) {
      try {
        await wf.WebViewCookieManager().clearCookies();
      } catch (_) {}
    }
    if (!mounted) return;
    if (!_initialized) {
      setState(() => _initialized = true);
    }
    await _controller.loadRequest(buildOplistBootstrapUri(_origin));
  }

  bool _tryCaptureUrl(String url) {
    if (_handledCallback) return false;
    final fragment = tryExtractOplistCallbackFragment(url, _origin);
    if (fragment == null) return false;
    _handledCallback = true;
    unawaited(_handleCallback(fragment));
    return true;
  }

  Future<void> _onPageFinished(String url) async {
    if (_handledCallback || !mounted) return;
    if (_tryCaptureUrl(url)) return;
    final uri = Uri.tryParse(url);
    final originUri = Uri.tryParse(_origin);
    if (uri == null || originUri == null) return;
    if (uri.scheme != originUri.scheme || uri.host != originUri.host) return;
    final js = uri.queryParameters.containsKey('__ttplay_auth') && uri.fragment.isEmpty
        ? buildOplistMobileBootstrapJs(widget.spec)
        : buildOplistMobileInspectJs(widget.spec);
    try {
      await _controller.runJavaScript(js);
    } catch (_) {}
  }

  void _onJsMessage(wf.JavaScriptMessage message) {
    if (!mounted || _handledCallback) return;
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map) return;
      final type = decoded['type'];
      final payload = decoded['payload'];
      if (type == 'callback' && payload is String && payload.trim().isNotEmpty) {
        _handledCallback = true;
        unawaited(_handleCallback(payload));
      } else if (type == 'error' && payload is String && payload.trim().isNotEmpty) {
        _handledCallback = true;
        setState(() => _error = payload.trim());
      }
    } catch (_) {}
  }

  Future<void> _handleCallback(String fragment) async {
    if (!mounted) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeOplistCallback(
        fragment: fragment,
        spec: widget.spec,
        origin: _origin,
        expectedAccountId: widget.expectedAccountId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(grant);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _handledCallback = false;
        _error = formatDriveUiError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reauth = widget.expectedAccountId != null && widget.expectedAccountId!.isNotEmpty;
    final error = _error;
    return Scaffold(
      appBar: AppBar(
        title: Text(reauth ? '重新授权${widget.spec.provider.label}' : '授权登录${widget.spec.provider.label}'),
        actions: [
          IconButton(
            tooltip: '清除登录态重试',
            onPressed: _verifying ? null : () => unawaited(_loadStartPage(clearCookies: true)),
            icon: const AppIcon(Symbols.delete_sweep_rounded),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _verifying ? null : () => unawaited(_controller.reload()),
            icon: const AppIcon(Symbols.refresh_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: _progress > 0 && _progress < 100
              ? LinearProgressIndicator(value: _progress / 100, minHeight: 2)
              : const SizedBox(height: 2),
        ),
      ),
      body: Stack(
        children: [
          if (_initialized) wf.WebViewWidget(controller: _controller),
          if (_verifying)
            ColoredBox(
              color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.55),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 14),
                        Text('正在验证${widget.spec.provider.label}账号信息…'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (error != null && !_verifying)
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surface,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MountErrorBanner(message: error),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => unawaited(_loadStartPage(clearCookies: false)),
                            child: const Text('重试'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => unawaited(_loadStartPage(clearCookies: true)),
                            child: const Text('清除登录态重试'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
