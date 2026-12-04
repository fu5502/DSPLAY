import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../library_cloud/cloud_api_client.dart';
import '../../storage/oauth_drive_provider.dart';
import '../../storage/storage_driver.dart';
import '../../storage/storage_mount.dart';
import '../../theme/mono_tokens.dart';
import '../../widgets/app_icon.dart';

/// Visual identity (tint + icon or short monogram) for a storage source.
@immutable
class StorageVisualSpec {
  const StorageVisualSpec({
    required this.tintDark,
    required this.tintLight,
    this.icon,
    this.iconFill = 0,
    this.monogram,
  }) : assert(icon != null || monogram != null);

  final Color tintDark;
  final Color tintLight;
  final IconData? icon;
  final double iconFill;
  final String? monogram;

  Color tintFor(Brightness brightness) => brightness == Brightness.dark ? tintDark : tintLight;
}

StorageVisualSpec storageVisualSpec(StorageKind kind, {OAuthDriveProvider? provider}) {
  if (kind == StorageKind.oauthDrive && provider != null) {
    return switch (provider) {
      OAuthDriveProvider.quarkFn => const StorageVisualSpec(
        tintDark: Color(0xFF8B9CFF),
        tintLight: Color(0xFF4353E8),
        monogram: '夸',
      ),
      OAuthDriveProvider.pan115 => const StorageVisualSpec(
        tintDark: Color(0xFF38BDF8),
        tintLight: Color(0xFF0284C7),
        monogram: '115',
      ),
      OAuthDriveProvider.pan123 => const StorageVisualSpec(
        tintDark: Color(0xFF60A5FA),
        tintLight: Color(0xFF2563EB),
        monogram: '123',
      ),
      OAuthDriveProvider.aliyun => const StorageVisualSpec(
        tintDark: Color(0xFFA78BFA),
        tintLight: Color(0xFF7C3AED),
        monogram: '阿',
      ),
      OAuthDriveProvider.baidu => const StorageVisualSpec(
        tintDark: Color(0xFFF87171),
        tintLight: Color(0xFFDC2626),
        monogram: '百',
      ),
      OAuthDriveProvider.oneDrivePersonal => const StorageVisualSpec(
        tintDark: Color(0xFF38BDF8),
        tintLight: Color(0xFF0078D4),
        icon: Symbols.cloud_rounded,
        iconFill: 1,
      ),
    };
  }
  return switch (kind) {
    StorageKind.local => const StorageVisualSpec(
      tintDark: Color(0xFF94A3B8),
      tintLight: Color(0xFF475569),
      icon: Symbols.folder_rounded,
      iconFill: 1,
    ),
    StorageKind.smb => const StorageVisualSpec(
      tintDark: Color(0xFF5EEAD4),
      tintLight: Color(0xFF0F766E),
      icon: Symbols.lan_rounded,
    ),
    StorageKind.webdav => const StorageVisualSpec(
      tintDark: Color(0xFFA5B4FC),
      tintLight: Color(0xFF4338CA),
      icon: Symbols.dns_rounded,
    ),
    StorageKind.quark => const StorageVisualSpec(
      tintDark: Color(0xFF8B9CFF),
      tintLight: Color(0xFF4353E8),
      monogram: '夸',
    ),
    StorageKind.oauthDrive => const StorageVisualSpec(
      tintDark: Color(0xFF38BDF8),
      tintLight: Color(0xFF0284C7),
      icon: Symbols.cloud_rounded,
      iconFill: 1,
    ),
  };
}

/// Safe surface/outline/text colors that work both inside [monoTheme] and in
/// plain [MaterialApp] widget tests without [MonoTokens].
({Color surface, Color outline, Color text, Color textMuted, Color bg}) storageThemeColors(BuildContext context) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final mono = theme.extension<MonoTokens>();
  if (mono != null) {
    return (surface: mono.surface, outline: mono.outline, text: mono.text, textMuted: mono.textMuted, bg: mono.bg);
  }
  return (
    surface: scheme.surfaceContainerLow,
    outline: scheme.outlineVariant,
    text: scheme.onSurface,
    textMuted: scheme.onSurfaceVariant,
    bg: scheme.surface,
  );
}

/// Consistent one-line description for every storage kind and OAuth provider.
String storageSourceDescription(StorageKind kind, {OAuthDriveProvider? provider, bool allowQuarkPc = false}) {
  if (kind == StorageKind.oauthDrive && provider != null) {
    return switch (provider) {
      OAuthDriveProvider.quarkFn => '通过 TTPlay 浏览器验证授权，本机直连播放并加密同步多端',
      OAuthDriveProvider.pan115 => '通过 115 官方网页授权绑定，本机直连播放并加密同步多端',
      OAuthDriveProvider.pan123 => '通过 123 云盘授权绑定，本机直连播放并加密同步多端',
      OAuthDriveProvider.aliyun => '通过阿里云盘授权绑定，本机直连播放并加密同步多端',
      OAuthDriveProvider.baidu => '通过百度网盘授权绑定，本机直连播放并加密同步多端',
      OAuthDriveProvider.oneDrivePersonal => '通过微软个人账号授权绑定，本机直连播放并加密同步多端',
    };
  }
  return switch (kind) {
    StorageKind.local => t.storage.kindDescription.local,
    StorageKind.smb => t.storage.kindDescription.smb,
    StorageKind.webdav => t.storage.kindDescription.webdav,
    StorageKind.quark => allowQuarkPc ? '默认飞牛 FN 浏览器授权，支持切换 PC 客户端扫码' : '通过飞牛 FN 浏览器授权访问夸克网盘',
    StorageKind.oauthDrive => '通过浏览器验证授权网盘并选择挂载目录',
  };
}

/// Formats a mount folder path for display, turning root `/` into a clear label.
String formatMountFolderLabel(String? path, {String rootLabel = '整个网盘（根目录）'}) {
  final trimmed = path?.trim() ?? '';
  if (trimmed.isEmpty || trimmed == '/') return rootLabel;
  return trimmed;
}

/// Extracts a clean user-facing error message without Dart exception class prefixes.
String formatDriveUiError(Object error) {
  if (error is CloudApiException) return error.message;
  if (error is StorageException) return error.message;
  var text = error.toString().trim();
  for (final prefix in const ['Bad state: ', 'Exception: ', 'FormatException: ', 'StateError: ']) {
    if (text.startsWith(prefix)) {
      text = text.substring(prefix.length).trim();
      break;
    }
  }
  return text.isEmpty ? '操作未完成，请重试' : text;
}

/// Rounded tinted badge with crisp stroke and icon or monogram per storage kind.
class StorageKindBadge extends StatelessWidget {
  const StorageKindBadge({super.key, required this.kind, this.provider, this.size = 44});

  final StorageKind kind;
  final OAuthDriveProvider? provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final spec = storageVisualSpec(kind, provider: provider);
    final tint = spec.tintFor(brightness);
    final radius = BorderRadius.circular(size * 0.28);

    Widget emblem;
    if (spec.monogram != null) {
      final text = spec.monogram!;
      final fontSize = text.length >= 3 ? size * 0.30 : size * 0.42;
      emblem = Text(
        text,
        style: TextStyle(
          color: tint,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: text.length >= 3 ? -0.4 : 0,
          height: 1.0,
        ),
      );
    } else {
      emblem = AppIcon(spec.icon!, size: size * 0.52, fill: spec.iconFill, color: tint);
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.16 : 0.11),
        border: Border.all(color: tint.withValues(alpha: isDark ? 0.30 : 0.22)),
        borderRadius: radius,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(child: emblem),
      ),
    );
  }
}
