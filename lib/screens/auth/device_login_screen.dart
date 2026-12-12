import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../library_cloud/cloud_api_client.dart';
import '../../session/account_qr_login.dart';
import '../../session/app_session_controller.dart';
import '../../theme/mono_tokens.dart';
import '../../theme/v3_surfaces.dart';
import '../../utils/device_identity.dart';
import '../../utils/platform_detector.dart';
import 'self_hosted_login_screen.dart';

Future<bool?> openAccountLogin(BuildContext context) {
  final tv = PlatformDetector.isTV();
  if (!tv && !PlatformDetector.isDesktop(context)) {
    return Navigator.of(
      context,
      rootNavigator: true,
    ).push<bool>(MaterialPageRoute(builder: (_) => const SelfHostedLoginScreen()));
  }
  Widget build(BuildContext ctx) =>
      DeviceLoginScreen(tv: tv, onSignedIn: () => Navigator.pop(ctx, true), onSkip: () => Navigator.pop(ctx, false));
  if (tv) return Navigator.of(context).push<bool>(MaterialPageRoute(builder: build));
  return showDialog<bool>(context: context, builder: build);
}

class DeviceLoginScreen extends StatefulWidget {
  const DeviceLoginScreen({super.key, required this.tv, required this.onSignedIn, required this.onSkip});
  final bool tv;
  final VoidCallback onSignedIn, onSkip;
  @override
  State<DeviceLoginScreen> createState() => _DeviceLoginState();
}

class _DeviceLoginState extends State<DeviceLoginScreen> {
  bool password = false, working = false;
  AccountQrLogin? ticket;
  String? error;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  bool current(int version) => mounted && version == generation && ModalRoute.of(context)?.isCurrent != false;

  Future<void> _start() async {
    final version = ++generation;
    final controller = context.read<AppSessionController>();
    final api = CloudApiClient(baseUrl: SelfHostedLoginScreen.defaultServerUrl, accessToken: '');
    AccountQrLogin? active;
    var consumed = false;
    try {
      final device = await DeviceIdentityService.resolve();
      if (!current(version)) return;
      active = await AccountQrLogin.start(
        api,
        deviceName: device.deviceName ?? device.deviceModel ?? (widget.tv ? 'DSplay TV' : 'DSplay PC'),
        platform: device.platform,
        deviceClass: widget.tv ? 'tv' : 'desktop',
      );
      if (!current(version)) return;
      setState(() => ticket = active);
      while (current(version)) {
        if (DateTime.now().millisecondsSinceEpoch >= active.expiresAt) throw const FormatException('二维码已过期。');
        await Future<void>.delayed(const Duration(milliseconds: 1250));
        if (!current(version)) return;
        final session = await active.poll();
        if (session != null) {
          consumed = true;
          if (current(version)) setState(() => working = true);
          final bound = await controller.completeQrLogin(session, isCurrent: () => current(version));
          if (current(version)) {
            if (bound) {
              widget.onSignedIn();
            } else {
              throw StateError('账号状态已变化，请重新扫码。');
            }
          }
          return;
        }
        if (current(version)) setState(() {});
      }
    } catch (e) {
      if (current(version)) {
        setState(() {
          error = e is FormatException ? e.message : '无法完成扫码登录，请重试。';
          working = false;
        });
      }
    } finally {
      if (!consumed && active != null) {
        try {
          await active.cancel();
        } catch (_) {
          /* The server also expires unused requests. */
        }
      }
      api.close();
    }
  }

  void _switchMethod() {
    generation++;
    setState(() {
      password = !password;
      ticket = null;
      error = null;
    });
    if (!password) unawaited(_start());
  }

  Widget _code(double size) {
    final qr = ticket;
    final second = qr == null
        ? 0
        : ((qr.expiresAt - DateTime.now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 300);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                blurRadius: 20,
                spreadRadius: 1,
              ),
            ],
          ),
          child: error != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black87),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          error = null;
                          ticket = null;
                        });
                        unawaited(_start());
                      },
                      child: const Text('刷新二维码', style: TextStyle(color: Colors.black)),
                    ),
                  ],
                )
              : qr == null || working
              ? const CircularProgressIndicator(color: Colors.black54)
              : qr.scanned
              ? const Text(
                  '已扫码\n请在手机上确认登录',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black, fontSize: 18),
                )
              : QrImageView(data: qr.code, padding: const EdgeInsets.all(3), backgroundColor: Colors.white),
        ),
        if (qr != null && error == null && !working) ...[
          const SizedBox(height: 10),
          Text('二维码有效期  ${second ~/ 60}:${(second % 60).toString().padLeft(2, '0')}'),
        ],
      ],
    );
  }

  Widget _panel(double size) {
    final title = password
        ? '密码登录 DSplay'
        : widget.tv
        ? '用手机扫码'
        : '扫码登录 DSplay';
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 18),
          if (password)
            SelfHostedLoginScreen(
              onSignedIn: widget.onSignedIn,
              onBusyChanged: (v) {
                if (mounted) setState(() => working = v);
              },
            )
          else
            _code(size),
          if (!password && !widget.tv)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text('打开手机 DSplay，点媒体库右上角头像\n选择「扫一扫登录」', textAlign: TextAlign.center),
            ),
          const SizedBox(height: 16),
          OutlinedButton(
            autofocus: widget.tv,
            onPressed: working ? null : _switchMethod,
            child: Text(password ? '使用手机扫码登录' : '使用账号密码登录'),
          ),
          if (widget.tv) TextButton(onPressed: working ? null : widget.onSkip, child: const Text('跳过登录，进入本机媒体库')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tTokens = maybeTokens(context);
    if (!widget.tv) {
      return PopScope(
        canPop: !working,
        child: Dialog(
          backgroundColor: tTokens?.surfaceElevated ?? colors.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: tTokens?.glassBorder ?? colors.outlineVariant),
          ),
          child: SizedBox(
            width: 448,
            child: Stack(
              alignment: Alignment.center,
              children: [
                _panel(216),
                Positioned(
                  top: 4,
                  right: 4,
                  child: IconButton(
                    tooltip: '关闭登录弹窗',
                    icon: const Icon(Icons.close),
                    onPressed: working ? null : widget.onSkip,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: !working,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/login-glacier.webp', fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x44081118), Color(0xd9081118)],
                ),
              ),
            ),
            const V3AmbientGlow(alignment: Alignment(-0.5, 0.4), radius: 1.0, opacity: 0.16),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 640;
                  final panel = Card(
                    color: (tTokens?.surface ?? colors.surface).withValues(alpha: 0.94),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: tTokens?.glassBorder ?? colors.outlineVariant),
                    ),
                    child: _panel((box.maxHeight * .36).clamp(140.0, 300.0)),
                  );
                  if (!wide) return Center(child: panel);
                  return Padding(
                    padding: EdgeInsets.symmetric(horizontal: box.maxWidth * .055, vertical: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Image.asset('assets/dsplay_icon.png', width: 44, height: 44),
                              const Spacer(),
                              const Text(
                                '登录这台电视',
                                style: TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                '打开手机 DSplay，点媒体库右上角头像，\n选择「扫一扫登录」。',
                                style: TextStyle(color: Colors.white, fontSize: 18),
                              ),
                              const SizedBox(height: 32),
                            ],
                          ),
                        ),
                        SizedBox(width: box.maxWidth * .39, child: panel),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
