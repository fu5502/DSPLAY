import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../media/media_backend.dart';
import '../theme/mono_tokens.dart';

/// Tiny SVG badge for a [MediaBackend] (Plex chevron / Jellyfin or Emby mark).
/// All assets render in `currentColor` so they pick up whatever foreground
/// the parent provides — pass [color] to override, otherwise inherits from
/// [DefaultTextStyle] / `IconTheme`.
class BackendBadge extends StatelessWidget {
  final MediaBackend backend;
  final double size;
  final Color? color;

  const BackendBadge({super.key, required this.backend, this.size = 16, this.color});

  @override
  Widget build(BuildContext context) {
    final tint =
        color ??
        DefaultTextStyle.of(context).style.color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    final asset = switch (backend) {
      MediaBackend.plex => 'assets/plex_chevron.svg',
      MediaBackend.jellyfin => 'assets/jellyfin_icon.svg',
      MediaBackend.emby => 'assets/emby_icon.svg',
    };
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      theme: SvgTheme(currentColor: tint),
    );
  }
}

/// Human-readable product name for a [MediaBackend].
String backendProductLabel(MediaBackend backend) => backend.dialect?.productName ?? 'Plex';

/// Rounded tinted brand icon badge matching `StorageKindBadge` on storage mounts.
class BackendIconBadge extends StatelessWidget {
  const BackendIconBadge({super.key, required this.backend, this.size = 44});

  final MediaBackend backend;
  final double size;

  static Color tintFor(MediaBackend backend, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (backend) {
      MediaBackend.emby => isDark ? const Color(0xFF52B54B) : const Color(0xFF388E3C),
      MediaBackend.jellyfin => isDark ? const Color(0xFF9F7AEA) : const Color(0xFF6B46C1),
      MediaBackend.plex => isDark ? const Color(0xFFF5B727) : const Color(0xFFC88200),
    };
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final tint = tintFor(backend, brightness);
    final radius = BorderRadius.circular(size * 0.28);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.16 : 0.11),
        border: Border.all(color: tint.withValues(alpha: isDark ? 0.30 : 0.22)),
        borderRadius: radius,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: BackendBadge(backend: backend, size: size * 0.54, color: tint),
        ),
      ),
    );
  }
}

/// Non-focusable header card shown at the top of server add/edit forms,
/// matching `MountHeaderCard` on storage mounts.
class ServerBrandHeaderCard extends StatelessWidget {
  const ServerBrandHeaderCard({super.key, required this.backend, required this.title, required this.subtitle});

  final MediaBackend backend;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = theme.extension<MonoTokens>();
    final surface = mono?.surface ?? scheme.surfaceContainerLow;
    final outline = mono?.outline ?? scheme.outlineVariant;
    final textMuted = mono?.textMuted ?? scheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        border: Border.all(color: outline),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            BackendIconBadge(backend: backend, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(color: textMuted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
