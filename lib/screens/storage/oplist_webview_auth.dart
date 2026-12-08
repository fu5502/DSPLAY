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
import '../../storage/drivers/guangyapan_api.dart';
import '../../storage/drivers/oauth_drive_grant.dart';
import '../../storage/drivers/oplist_oauth.dart';
import '../../storage/drivers/pan139_api.dart';
import '../../storage/drivers/quark_fn_oauth.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../storage/storage_mount.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/desktop_top_bar.dart';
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

/// Whether [provider] on [platform] should use the embedded WebView auth flow.
bool shouldUseOplistWebViewAuth(OAuthDriveProvider provider, TargetPlatform platform) {
  if (oplistSpecFor(provider) == null && provider != OAuthDriveProvider.quarkFn && !provider.usesDirectWebViewAuth) {
    return false;
  }
  if (debugOplistWebViewAuthRunner != null) return true;
  return supportsOplistWebViewAuth(platform);
}

/// Opens a desktop native WebView window (`desktop_webview_window`) or an in-app
/// mobile WebView route (`webview_flutter`) to authorize via `api.oplist.org`,
/// Feiniu (`quark-fn`), or direct cloud-drive login (`guangyapan`, `139`).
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
  if (spec == null && provider != OAuthDriveProvider.quarkFn && !provider.usesDirectWebViewAuth) {
    throw UnsupportedError('内置 WebView 暂不支持 ${provider.label}');
  }
  final platform = Theme.of(context).platform;
  return switch (platform) {
    TargetPlatform.windows || TargetPlatform.macOS => showDialog<OAuthDriveGrant>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DesktopOplistAuthDialog(
        provider: provider,
        spec: spec,
        expectedAccountId: expectedAccountId,
        forceFreshSession: forceFreshSession,
      ),
    ),
    TargetPlatform.android || TargetPlatform.iOS => Navigator.of(context).push<OAuthDriveGrant>(
      MaterialPageRoute<OAuthDriveGrant>(
        settings: RouteSettings(name: '/mounts/oplist-auth/${provider.id}'),
        builder: (_) => _OplistMobileWebViewPage(
          provider: provider,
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
    final grant = await fetchOplistIdentityAndBuildGrant(
      httpClient: client,
      spec: spec,
      tokens: payload,
      origin: origin,
    );
    final expected = expectedAccountId?.trim() ?? '';
    if (expected.isNotEmpty && grant.subject != expected) {
      throw StateError('请选择原挂载绑定的网盘账号');
    }
    return grant;
  } finally {
    client.close();
  }
}

Future<OAuthDriveGrant> _completeQuarkFnCallback({
  required String? nonce,
  required String? error,
  required String? expectedAccountId,
}) async {
  final errText = error?.trim() ?? '';
  if (errText.isNotEmpty) {
    throw StateError('网盘授权已取消 ($errText)');
  }
  final cleanedNonce = nonce?.trim() ?? '';
  if (cleanedNonce.isEmpty) {
    throw StateError('飞牛未返回授权凭证，请重试');
  }
  final client = createOplistHttpClient();
  try {
    final grant = await exchangeQuarkFnNonceAndBuildGrant(httpClient: client, nonce: cleanedNonce);
    final expected = expectedAccountId?.trim() ?? '';
    if (expected.isNotEmpty && grant.subject != expected) {
      throw StateError('请选择原挂载绑定的网盘账号');
    }
    return grant;
  } finally {
    client.close();
  }
}

bool _isAllowedDirectOrigin(OAuthDriveProvider provider, String urlOrOrigin) {
  final host = Uri.tryParse(urlOrOrigin)?.host.toLowerCase() ?? '';
  if (host.isEmpty) return false;
  return switch (provider) {
    OAuthDriveProvider.guangyapan => host == 'guangyapan.com' || host.endsWith('.guangyapan.com'),
    OAuthDriveProvider.pan139 => host == '139.com' || host.endsWith('.139.com'),
    _ => false,
  };
}

String? _buildDirectCaptureScript(OAuthDriveProvider provider, {required bool isDesktop}) {
  return switch (provider) {
    OAuthDriveProvider.guangyapan => buildGuangyapanCaptureScript(isDesktop: isDesktop),
    OAuthDriveProvider.pan139 => buildPan139CaptureScript(isDesktop: isDesktop),
    _ => null,
  };
}

Future<OAuthDriveGrant> _completeDirectWebViewAuth(
  OAuthDriveProvider provider,
  Map<String, dynamic> payload, {
  required String? expectedAccountId,
}) async {
  final client = createOplistHttpClient();
  try {
    final OAuthDriveGrant grant = switch (provider) {
      OAuthDriveProvider.guangyapan => await buildGuangyapanGrantFromCapture(httpClient: client, raw: payload),
      OAuthDriveProvider.pan139 => await buildPan139GrantFromCapture(httpClient: client, raw: payload),
      _ => throw UnsupportedError('内置 WebView 暂不支持 ${provider.label}'),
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
  const _DesktopOplistAuthDialog({
    required this.provider,
    this.spec,
    this.expectedAccountId,
    this.forceFreshSession = false,
  });

  final OAuthDriveProvider provider;
  final OplistProviderSpec? spec;
  final String? expectedAccountId;
  final bool forceFreshSession;

  @override
  State<_DesktopOplistAuthDialog> createState() => _DesktopOplistAuthDialogState();
}

class _DesktopOplistAuthDialogState extends State<_DesktopOplistAuthDialog> {
  Webview? _webview;
  VoidCallback? _navListener;
  StreamSubscription<WebviewLoadError>? _loadErrorSub;
  bool _opening = true;
  bool _verifying = false;
  bool _completed = false;
  bool _disposed = false;
  bool _closingProgrammatically = false;
  int _generation = 0;
  String? _error;

  String get _origin => widget.spec?.defaultOrigin ?? OAuthDriveGrant.defaultOplistOrigin;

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
    unawaited(_loadErrorSub?.cancel());
    _loadErrorSub = null;
    unawaited(_closeWebview());
    super.dispose();
  }

  Future<String> _resolveUserDataFolder() async {
    final subDir = widget.provider.usesDirectWebViewAuth ? 'drive_auth_${widget.provider.id}' : 'oplist_auth';
    try {
      final supportDir = await getApplicationSupportDirectory();
      return p.join(supportDir.path, 'WebView2', subDir);
    } catch (_) {
      return p.join(Directory.systemTemp.path, 'ttplay_webview2_$subDir');
    }
  }

  Future<void> _closeWebview() async {
    final webview = _webview;
    final listener = _navListener;
    final loadErrorSub = _loadErrorSub;
    _webview = null;
    _navListener = null;
    _loadErrorSub = null;
    if (loadErrorSub != null) {
      unawaited(loadErrorSub.cancel());
    }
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

      final spec = widget.spec;
      final isDirect = widget.provider.usesDirectWebViewAuth;
      final String launchUrl;
      if (spec != null) {
        launchUrl = buildOplistBootstrapUri(_origin).toString();
      } else if (widget.provider == OAuthDriveProvider.guangyapan) {
        launchUrl = guangyapanWebLoginUrl;
      } else if (widget.provider == OAuthDriveProvider.pan139) {
        launchUrl = pan139WebLoginUrl;
      } else {
        final client = createOplistHttpClient();
        try {
          launchUrl = (await fetchQuarkFnAuthUrl(httpClient: client)).toString();
        } finally {
          client.close();
        }
        if (_disposed || !mounted || gen != _generation) return;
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
          title: '授权登录${widget.provider.label}',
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

      void onQuarkFnCallback(({String? nonce, String? error}) cb) {
        if (handledCallback || _disposed || !mounted || gen != _generation) return;
        handledCallback = true;
        unawaited(_handleQuarkFnCallback(gen, nonce: cb.nonce, error: cb.error));
      }

      void onErrorReported(String message) {
        if (handledCallback || _disposed || !mounted || gen != _generation) return;
        handledCallback = true;
        unawaited(_failAndCloseWebview(gen, message));
      }

      void onDirectCaptured(Map<String, dynamic> payload) {
        if (handledCallback || _disposed || !mounted || gen != _generation) return;
        handledCallback = true;
        unawaited(_handleDirectCapture(gen, payload));
      }

      if (spec != null) {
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
      } else if (isDirect) {
        webview.addJavaScriptMessageHandler('direct_auth_captured', (message) {
          if (!_isAllowedDirectOrigin(widget.provider, message.origin)) return;
          final data = message.data;
          if (data is! String || data.trim().isEmpty) return;
          try {
            final decoded = jsonDecode(data);
            if (decoded is Map) {
              onDirectCaptured(decoded.cast<String, dynamic>());
            }
          } catch (_) {}
        });
      }

      await webview.setOnUrlRequestCallback((url) {
        if (spec != null) {
          final fragment = tryExtractOplistCallbackFragment(url, _origin);
          if (fragment != null) {
            onFragmentCaptured(fragment);
            return false;
          }
        } else if (!isDirect) {
          final cb = tryParseQuarkFnCallbackUrl(url);
          if (cb != null) {
            onQuarkFnCallback(cb);
            return false;
          }
        }
        return true;
      });

      void navListener() {
        final currentUrl = webview.navigationState.value.url;
        if (currentUrl == null) return;
        if (spec != null) {
          final fragment = tryExtractOplistCallbackFragment(currentUrl, _origin);
          if (fragment != null) {
            onFragmentCaptured(fragment);
          }
        } else if (!isDirect) {
          final cb = tryParseQuarkFnCallbackUrl(currentUrl);
          if (cb != null) {
            onQuarkFnCallback(cb);
          }
        }
      }

      _navListener = navListener;
      webview.navigationState.addListener(navListener);

      if (spec == null && !isDirect) {
        _loadErrorSub = webview.onLoadError.listen((err) {
          final cb = tryParseQuarkFnCallbackUrl(err.url);
          if (cb != null) {
            onQuarkFnCallback(cb);
          }
        });
      }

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

      if (spec != null) {
        await webview.addScriptToExecuteOnDocumentCreated(buildOplistDesktopInitScript(_origin, spec));
        if (_disposed || !mounted || gen != _generation) return;
      } else if (isDirect) {
        final directScript = _buildDirectCaptureScript(widget.provider, isDesktop: true);
        if (directScript != null) {
          await webview.addScriptToExecuteOnDocumentCreated(directScript);
          if (_disposed || !mounted || gen != _generation) return;
        }
      }

      await webview.launch(launchUrl);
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
    final spec = widget.spec;
    if (spec == null) return;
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
        spec: spec,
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

  Future<void> _handleQuarkFnCallback(int gen, {required String? nonce, required String? error}) async {
    await _closeWebview();
    if (_disposed || !mounted || gen != _generation) return;
    setState(() {
      _opening = false;
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeQuarkFnCallback(
        nonce: nonce,
        error: error,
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

  Future<void> _handleDirectCapture(int gen, Map<String, dynamic> payload) async {
    await _closeWebview();
    if (_disposed || !mounted || gen != _generation) return;
    setState(() {
      _opening = false;
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeDirectWebViewAuth(
        widget.provider,
        payload,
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
                                ? '正在验证${widget.provider.label}账号信息…'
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
  const _OplistMobileWebViewPage({
    required this.provider,
    this.spec,
    this.expectedAccountId,
    this.forceFreshSession = false,
  });

  final OAuthDriveProvider provider;
  final OplistProviderSpec? spec;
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

  String get _origin => widget.spec?.defaultOrigin ?? OAuthDriveGrant.defaultOplistOrigin;

  @override
  void initState() {
    super.initState();
    _controller = wf.WebViewController()
      ..setJavaScriptMode(wf.JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('TtplayOplist', onMessageReceived: _onJsMessage)
      ..addJavaScriptChannel('TtplayDirectAuth', onMessageReceived: _onDirectJsMessage)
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
          onPageStarted: (url) {
            _tryCaptureUrl(url);
            unawaited(_injectDirectCaptureIfNeeded(url));
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null) _tryCaptureUrl(url);
          },
          onPageFinished: _onPageFinished,
          onWebResourceError: (error) {
            final errUrl = error.url;
            if (errUrl != null && _tryCaptureUrl(errUrl)) {
              return;
            }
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

    final Uri targetUri;
    final spec = widget.spec;
    if (spec != null) {
      targetUri = buildOplistBootstrapUri(_origin);
    } else if (widget.provider == OAuthDriveProvider.guangyapan) {
      targetUri = Uri.parse(guangyapanWebLoginUrl);
    } else if (widget.provider == OAuthDriveProvider.pan139) {
      targetUri = Uri.parse(pan139WebLoginUrl);
    } else {
      final client = createOplistHttpClient();
      try {
        targetUri = await fetchQuarkFnAuthUrl(httpClient: client);
      } catch (e) {
        if (!mounted) return;
        setState(() => _error = formatDriveUiError(e));
        return;
      } finally {
        client.close();
      }
      if (!mounted) return;
    }

    if (!_initialized) {
      setState(() => _initialized = true);
    }
    await _controller.loadRequest(targetUri);
  }

  bool _tryCaptureUrl(String url) {
    if (_handledCallback) return false;
    final spec = widget.spec;
    if (spec != null) {
      final fragment = tryExtractOplistCallbackFragment(url, _origin);
      if (fragment == null) return false;
      _handledCallback = true;
      unawaited(_handleCallback(fragment));
      return true;
    }
    if (widget.provider.usesDirectWebViewAuth) return false;
    final cb = tryParseQuarkFnCallbackUrl(url);
    if (cb == null) return false;
    _handledCallback = true;
    unawaited(_handleQuarkFnCallback(nonce: cb.nonce, error: cb.error));
    return true;
  }

  Future<void> _injectDirectCaptureIfNeeded(String url) async {
    if (_handledCallback || !mounted || !widget.provider.usesDirectWebViewAuth) return;
    if (!_isAllowedDirectOrigin(widget.provider, url)) return;
    final script = _buildDirectCaptureScript(widget.provider, isDesktop: false);
    if (script == null) return;
    try {
      await _controller.runJavaScript(script);
    } catch (_) {}
  }

  Future<void> _onPageFinished(String url) async {
    if (_handledCallback || !mounted) return;
    if (_tryCaptureUrl(url)) return;
    if (widget.provider.usesDirectWebViewAuth) {
      await _injectDirectCaptureIfNeeded(url);
      return;
    }
    final spec = widget.spec;
    if (spec == null) return;
    final uri = Uri.tryParse(url);
    final originUri = Uri.tryParse(_origin);
    if (uri == null || originUri == null) return;
    if (uri.scheme != originUri.scheme || uri.host != originUri.host) return;
    final js = uri.queryParameters.containsKey('__ttplay_auth') && uri.fragment.isEmpty
        ? buildOplistMobileBootstrapJs(spec)
        : buildOplistMobileInspectJs(spec);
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

  void _onDirectJsMessage(wf.JavaScriptMessage message) {
    if (!mounted || _handledCallback || !widget.provider.usesDirectWebViewAuth) return;
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map) return;
      _handledCallback = true;
      unawaited(_handleDirectCapture(decoded.cast<String, dynamic>()));
    } catch (_) {}
  }

  Future<void> _handleDirectCapture(Map<String, dynamic> payload) async {
    if (!mounted) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeDirectWebViewAuth(
        widget.provider,
        payload,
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

  Future<void> _handleCallback(String fragment) async {
    final spec = widget.spec;
    if (spec == null || !mounted) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeOplistCallback(
        fragment: fragment,
        spec: spec,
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

  Future<void> _handleQuarkFnCallback({required String? nonce, required String? error}) async {
    if (!mounted) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final grant = await _completeQuarkFnCallback(
        nonce: nonce,
        error: error,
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
    final inDesktopTopBar = DesktopTopBarScope.isActive(context);
    final actionIcons = <Widget>[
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
    ];
    final progressBar = _progress > 0 && _progress < 100
        ? LinearProgressIndicator(value: _progress / 100, minHeight: 2)
        : const SizedBox(height: 2);
    final webViewStack = Stack(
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
                      Text('正在验证${widget.provider.label}账号信息…'),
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
    );

    return Scaffold(
      appBar: inDesktopTopBar
          ? null
          : AppBar(
              title: Text(reauth ? '重新授权${widget.provider.label}' : '授权登录${widget.provider.label}'),
              actions: actionIcons,
              bottom: PreferredSize(preferredSize: const Size.fromHeight(2), child: progressBar),
            ),
      body: inDesktopTopBar
          ? Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                  child: Row(mainAxisAlignment: MainAxisAlignment.end, children: actionIcons),
                ),
                progressBar,
                Expanded(child: webViewStack),
              ],
            )
          : webViewStack,
    );
  }
}
