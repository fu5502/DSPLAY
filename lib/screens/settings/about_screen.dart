import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ttplay/widgets/app_icon.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../i18n/strings.g.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/app_logger.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/settings_section.dart';
import 'licenses_screen.dart';

const String _gitCommit = String.fromEnvironment('GIT_COMMIT');
const String _websiteUrl = 'https://play.ttai.net';
const String _repoUrl = 'https://github.com/ttainet/TTPlay';
const String _upstreamUrl = 'https://github.com/edde746/plezy';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<PackageInfo> _packageInfoFuture = PackageInfo.fromPlatform();

  static String _formatVersion(String rawVersion) {
    final version = rawVersion.trim();
    final commit = _gitCommit.trim();
    final shortCommit = commit.length >= 7 ? commit.substring(0, 7) : commit;
    if (version.isNotEmpty && shortCommit.isNotEmpty) {
      return '$version ($shortCommit)';
    }
    return version;
  }

  static Future<void> _launchExternalUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      appLogger.w('Failed to launch URL: $url', error: e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tTokens = tokens(context);
    final theme = Theme.of(context);
    final appName = t.app.title;

    return FutureBuilder<PackageInfo>(
      future: _packageInfoFuture,
      builder: (context, snapshot) {
        final versionText = _formatVersion(snapshot.data?.version ?? '');
        final bodyChildren = [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            decoration: BoxDecoration(
              color: tTokens.surface,
              borderRadius: BorderRadius.circular(tTokens.radiusLg),
              border: Border.all(color: tTokens.outline),
            ),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset('assets/ttplay.png', width: 76, height: 76),
                ),
                const SizedBox(height: 16),
                Text(
                  appName,
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold, color: tTokens.text),
                ),
                if (versionText.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _InfoPill(
                    label: t.about.versionLabel(version: versionText),
                    backgroundColor: tTokens.surfaceElevated,
                    borderColor: tTokens.outline,
                    textColor: tTokens.textMuted,
                  ),
                ],
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Text(
                    t.about.appDescription,
                    style: theme.textTheme.bodyMedium?.copyWith(color: tTokens.textMuted, height: 1.5),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 14),
                _InfoPill(
                  label: t.about.basedOnPlezyBadge,
                  backgroundColor: tTokens.surfaceElevated,
                  borderColor: tTokens.outline,
                  textColor: tTokens.text,
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          SettingsGroup(
            margin: EdgeInsets.zero,
            children: [
              FocusableListTile(
                leading: const AppIcon(Symbols.language_rounded, fill: 1),
                title: Text(t.about.website),
                subtitle: const Text('play.ttai.net'),
                trailing: const AppIcon(Symbols.open_in_new_rounded, fill: 1),
                onTap: () => _launchExternalUrl(_websiteUrl),
              ),
              FocusableListTile(
                leading: const AppIcon(Symbols.code_rounded, fill: 1),
                title: Text(t.about.sourceCode),
                subtitle: const Text('github.com/ttainet/TTPlay'),
                trailing: const AppIcon(Symbols.open_in_new_rounded, fill: 1),
                onTap: () => _launchExternalUrl(_repoUrl),
              ),
              FocusableListTile(
                leading: const AppIcon(Symbols.account_tree_rounded, fill: 1),
                title: Text(t.about.upstreamProject),
                subtitle: Text(t.about.upstreamProjectDescription),
                trailing: const AppIcon(Symbols.open_in_new_rounded, fill: 1),
                onTap: () => _launchExternalUrl(_upstreamUrl),
              ),
              FocusableListTile(
                leading: const AppIcon(Symbols.description_rounded, fill: 1),
                title: Text(t.about.openSourceLicenses),
                subtitle: Text(t.about.viewLicensesDescription),
                trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (context) => const LicensesScreen()));
                },
              ),
            ],
          ),

          const SizedBox(height: 20),

          Center(
            child: Text(
              t.about.copyright,
              style: theme.textTheme.bodySmall?.copyWith(color: tTokens.textMuted),
              textAlign: TextAlign.center,
            ),
          ),

          const SizedBox(height: 16),
        ];

        if (widget.embedded) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: bodyChildren),
          );
        }

        return FocusedScrollScaffold(
          title: Text(t.about.title),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(delegate: SliverChildListDelegate(bodyChildren)),
            ),
          ],
        );
      },
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(MonoTokens.radiusFull),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: textColor, fontWeight: FontWeight.w500),
      ),
    );
  }
}
