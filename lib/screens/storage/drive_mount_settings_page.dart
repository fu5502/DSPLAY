import 'package:flutter/material.dart';

import '../../i18n/strings.g.dart';
import '../../storage/drivers/quark_storage_driver.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../storage/storage_mount.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/desktop_top_bar.dart';
import 'mount_form_widgets.dart';
import 'mounts_screen.dart' show storageContentMaxWidth, storageKindLabel;
import 'oauth_drive_form.dart';
import 'quark_mode_picker.dart';
import 'storage_visuals.dart';

abstract class DriveMountSettingsPage extends StatelessWidget {
  const DriveMountSettingsPage(this.provider, {super.key, this.mount, required this.onSaved});

  final OAuthDriveProvider provider;
  final StorageMount? mount;
  final VoidCallback onSaved;

  factory DriveMountSettingsPage.forProvider(
    OAuthDriveProvider provider, {
    StorageMount? mount,
    required VoidCallback onSaved,
  }) {
    final buildPage = switch (provider) {
      OAuthDriveProvider.pan115 => Pan115MountSettingsPage.new,
      OAuthDriveProvider.pan123 => Pan123MountSettingsPage.new,
      OAuthDriveProvider.oneDrivePersonal => OneDrivePersonalMountSettingsPage.new,
      OAuthDriveProvider.aliyun => AliyunMountSettingsPage.new,
      OAuthDriveProvider.baidu => BaiduMountSettingsPage.new,
      OAuthDriveProvider.quarkFn => QuarkFnMountSettingsPage.new,
    };
    return buildPage(mount: mount, onSaved: onSaved);
  }

  static Future<bool?> open(BuildContext context, OAuthDriveProvider provider) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        settings: RouteSettings(name: '/mounts/add/${provider.id}'),
        builder: (context) =>
            DriveMountSettingsPage.forProvider(provider, onSaved: () => Navigator.of(context).pop(true)),
      ),
    );
  }

  List<Widget> settings(
    BuildContext context, {
    Key? formKey,
    ValueChanged<OAuthDriveFormSnapshot>? onFormStateChanged,
    bool externalSubmit = false,
  }) => [
    OAuthDriveForm(
      key: formKey,
      provider: provider,
      mount: mount,
      onSaved: onSaved,
      externalSubmit: externalSubmit,
      onStateChanged: onFormStateChanged,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (PlatformDetector.isTV()) {
      return buildTvMountReadOnlyScaffold(context, title: provider.label);
    }
    return _DriveMountSettingsScaffold(page: this);
  }
}

class _DriveMountSettingsScaffold extends StatefulWidget {
  const _DriveMountSettingsScaffold({required this.page});

  final DriveMountSettingsPage page;

  @override
  State<_DriveMountSettingsScaffold> createState() => _DriveMountSettingsScaffoldState();
}

class _DriveMountSettingsScaffoldState extends State<_DriveMountSettingsScaffold> {
  final _formKey = GlobalKey<OAuthDriveFormState>();
  OAuthDriveFormSnapshot _snapshot = (canSave: false, busy: false, error: null);

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final provider = page.provider;
    final editing = page.mount != null;

    return PopScope(
      canPop: !_snapshot.busy,
      child: Scaffold(
        appBar: DesktopTopBarScope.isActive(context) ? null : AppBar(title: Text(provider.label)),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: storageContentMaxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                MountHeaderCard(
                  kind: StorageKind.oauthDrive,
                  provider: provider,
                  title: storageKindLabel(StorageKind.oauthDrive, provider: provider),
                  subtitle: storageSourceDescription(StorageKind.oauthDrive, provider: provider),
                  onChangeType: editing || _snapshot.busy ? null : () => Navigator.of(context).pop(false),
                ),
                const SizedBox(height: 16),
                ...page.settings(
                  context,
                  formKey: _formKey,
                  externalSubmit: true,
                  onFormStateChanged: (next) {
                    if (mounted) setState(() => _snapshot = next);
                  },
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: MountBottomActionBar(
          saving: _snapshot.busy,
          enabled: _snapshot.canSave,
          error: _snapshot.error,
          label: editing ? t.storage.testAndSave : '测试连接并保存挂载',
          onPressed: () => _formKey.currentState?.submit(),
        ),
      ),
    );
  }
}

class Pan115MountSettingsPage extends DriveMountSettingsPage {
  const Pan115MountSettingsPage({super.key, super.mount, required super.onSaved}) : super(OAuthDriveProvider.pan115);
}

class Pan123MountSettingsPage extends DriveMountSettingsPage {
  const Pan123MountSettingsPage({super.key, super.mount, required super.onSaved}) : super(OAuthDriveProvider.pan123);
}

class OneDrivePersonalMountSettingsPage extends DriveMountSettingsPage {
  const OneDrivePersonalMountSettingsPage({super.key, super.mount, required super.onSaved})
    : super(OAuthDriveProvider.oneDrivePersonal);
}

class AliyunMountSettingsPage extends DriveMountSettingsPage {
  const AliyunMountSettingsPage({super.key, super.mount, required super.onSaved}) : super(OAuthDriveProvider.aliyun);
}

class BaiduMountSettingsPage extends DriveMountSettingsPage {
  const BaiduMountSettingsPage({super.key, super.mount, required super.onSaved}) : super(OAuthDriveProvider.baidu);
}

class QuarkFnMountSettingsPage extends DriveMountSettingsPage {
  const QuarkFnMountSettingsPage({super.key, super.mount, required super.onSaved}) : super(OAuthDriveProvider.quarkFn);

  @override
  List<Widget> settings(
    BuildContext context, {
    Key? formKey,
    ValueChanged<OAuthDriveFormSnapshot>? onFormStateChanged,
    bool externalSubmit = false,
  }) {
    final allowPc = !PlatformDetector.isTV() && PlatformDetector.isDesktop(context);
    return [
      if (allowPc) ...[
        QuarkModePicker(
          mode: QuarkMode.pc,
          fnSelected: true,
          onChanged: mount != null ? null : (_) => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 16),
      ],
      ...super.settings(
        context,
        formKey: formKey,
        onFormStateChanged: onFormStateChanged,
        externalSubmit: externalSubmit,
      ),
    ];
  }
}
