import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../library_cloud/cloud_api_client.dart';
import '../../session/account_qr_login.dart';
import '../../session/app_session_controller.dart';
import '../../session/app_session_models.dart';
import '../../services/file_picker_service.dart';

class PhoneAccountQrScreen extends StatefulWidget {
  const PhoneAccountQrScreen({super.key});
  static const menuLabel = '扫一扫登录';

  static bool canAuthorize(SelfHostedSession? session) =>
      session?.accountId?.isNotEmpty == true && session?.masterKeyB64?.isNotEmpty == true;

  static Future<void> open(BuildContext context) async {
    if (!canAuthorize(context.read<AppSessionController>().selfHostedSession)) return;
    final approved = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<bool>(MaterialPageRoute(builder: (_) => const PhoneAccountQrScreen()));
    if (approved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已授权设备登录')));
    }
  }

  @override
  State<PhoneAccountQrScreen> createState() => _PhoneAccountQrState();
}

class _PhoneAccountQrState extends State<PhoneAccountQrScreen> {
  final scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool busy = false;
  bool picking = false;
  String? error;
  @override
  void dispose() {
    unawaited(scanner.dispose());
    super.dispose();
  }

  Future<void> _pickCode() async {
    if (busy || picking) return;
    setState(() => picking = true);
    try {
      final file = await FilePickerService.instance.pickFiles(type: FileType.image);
      if (!mounted || file == null) return;
      final path = file.files.firstOrNull?.path;
      final result = path == null ? null : await scanner.analyzeImage(path);
      if (!mounted) return;
      if (result == null || result.barcodes.isEmpty) throw const FormatException('图片中没有找到登录二维码');
      setState(() => picking = false);
      await _detected(result);
    } catch (e) {
      if (mounted) setState(() => error = '无法识别图片。$e');
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> _detected(BarcodeCapture capture) async {
    final code = capture.barcodes.firstOrNull?.rawValue;
    if (busy || picking || code == null || code.isEmpty) return;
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
      final server = Uri.tryParse(account.serverUrl);
      final host = server == null
          ? ''
          : server.hasPort
          ? '${server.host}:${server.port}'
          : server.host;
      final serverName = account.serverName?.trim();
      final nickname = account.nickname?.trim();
      final approved = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(target.prompt, style: Theme.of(ctx).textTheme.headlineSmall),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(switch (target.deviceClass) {
                    'web' => Icons.language,
                    'desktop' => Icons.computer,
                    _ => Icons.tv,
                  }),
                  title: Text(target.deviceName),
                  subtitle: Text(target.platform),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(target.deviceClass == 'web' ? '网站' : '服务器'),
                  subtitle: Text(
                    target.deviceClass == 'web' || serverName == null || serverName.isEmpty || serverName == host
                        ? host
                        : '$serverName · $host',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('登录账号'),
                  subtitle: Text(
                    nickname == null || nickname.isEmpty || nickname == account.username
                        ? account.username
                        : '$nickname · ${account.username}',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确认授权登录')),
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
              ],
            ),
          ),
        ),
      );
      if (!mounted) return;
      if (controller.selfHostedSession?.accessToken != account.accessToken) {
        Navigator.pop(context, false);
        return;
      }
      if (approved != true) {
        await target.decline(api);
        if (mounted) Navigator.pop(context, false);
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
    appBar: AppBar(
      title: const Text('扫描登录二维码'),
      actions: [
        IconButton(
          tooltip: '从图片识别',
          onPressed: busy || picking ? null : _pickCode,
          icon: const Icon(Icons.photo_library_outlined),
        ),
      ],
    ),
    body: error == null
        ? MobileScanner(controller: scanner, onDetect: _detected)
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
