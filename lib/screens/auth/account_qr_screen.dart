import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../library/scrapers/server_metadata_provider.dart';
import '../../library_cloud/cloud_api_client.dart';
import '../../session/account_qr_login.dart';
import '../../session/app_session_controller.dart';

class TvAccountQrScreen extends StatefulWidget {
  const TvAccountQrScreen({super.key});
  @override
  State<TvAccountQrScreen> createState() => _TvAccountQrState();
}

class _TvAccountQrState extends State<TvAccountQrScreen> {
  final api = CloudApiClient(baseUrl: ServerMetadataProvider.defaultOfficialMetadataUrl, accessToken: '');
  AccountQrLogin? qr;
  String? error;
  bool binding = false;
  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      error = null;
      qr = null;
    });
    final controller = context.read<AppSessionController>();
    try {
      final auth = await AccountQrLogin.start(
        api,
        deviceName: Platform.localHostname,
        platform: Platform.operatingSystem,
      );
      if (!mounted) return;
      setState(() => qr = auth);
      while (mounted && DateTime.now().millisecondsSinceEpoch < auth.expiresAt) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!mounted) return;
        final account = await auth.poll();
        if (account == null) continue;
        if (mounted) setState(() => binding = true);
        final active = await controller.completeQrLogin(
          account,
          isCurrent: () => mounted && ModalRoute.of(context)?.isCurrent == true,
        );
        if (mounted && active) Navigator.of(context).pop(true);
        return;
      }
      if (mounted) setState(() => error = '二维码已过期。');
    } catch (e) {
      if (mounted) {
        setState(() {
          binding = false;
          error = '扫码登录未完成。$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !binding,
    child: Scaffold(
      appBar: AppBar(title: const Text('扫码登录电视')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error case final message?) ...[
                Text(message),
                TextButton(onPressed: _start, child: const Text('刷新二维码')),
              ] else if (qr case final current?) ...[
                QrImageView(data: current.code, size: 220, backgroundColor: Colors.white),
                const SizedBox(height: 12),
                Text(binding ? '正在恢复账号…' : '在已登录的手机上打开「设置 → 账号与同步 → 扫码登录电视」。'),
              ] else
                const CircularProgressIndicator(),
            ],
          ),
        ),
      ),
    ),
  );
}

class PhoneAccountQrScreen extends StatefulWidget {
  const PhoneAccountQrScreen({super.key});
  @override
  State<PhoneAccountQrScreen> createState() => _PhoneAccountQrState();
}

class _PhoneAccountQrState extends State<PhoneAccountQrScreen> {
  bool busy = false;
  String? error;
  Future<void> _detected(BarcodeCapture capture) async {
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (busy || code == null || code.isEmpty) return;
    final controller = context.read<AppSessionController>();
    final account = controller.selfHostedSession;
    if (account == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    final api = CloudApiClient(baseUrl: account.serverUrl, accessToken: account.accessToken);
    try {
      final target = await AccountQrLogin.inspect(api, code);
      if (!mounted) return;
      final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('登录这台电视？'),
          content: Text(
            '${target.deviceName}（${target.platform}）将能访问「${account.nickname ?? account.username}」的片库和同步凭据。',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确认登录')),
          ],
        ),
      );
      if (!mounted || controller.selfHostedSession?.accessToken != account.accessToken) return;
      if (approved != true) {
        Navigator.pop(context, false);
        return;
      }
      await target.confirm(api, account);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = '授权未完成。$e');
    } finally {
      api.close();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('扫码登录电视')),
    body: error == null
        ? MobileScanner(onDetect: _detected)
        : Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error!),
                TextButton(
                  onPressed: () => setState(() {
                    busy = false;
                    error = null;
                  }),
                  child: const Text('重新扫描'),
                ),
              ],
            ),
          ),
  );
}
