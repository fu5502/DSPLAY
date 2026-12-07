import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/settings_service.dart';
import '../../theme/mono_tokens.dart';
import '../../theme/v3_surfaces.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';

class SubtitleStylingScreen extends StatelessWidget {
  const SubtitleStylingScreen({super.key, this.embedded = false});

  final bool embedded;

  String _assOverrideLabel(SubAssOverride value) {
    return switch (value) {
      SubAssOverride.no => t.common.no,
      SubAssOverride.yes => t.common.yes,
      SubAssOverride.scale => t.subtitlingStyling.overrideScale,
      SubAssOverride.force => t.subtitlingStyling.overrideForce,
      SubAssOverride.strip => t.subtitlingStyling.overrideStrip,
    };
  }

  String _formatPosition(int value) {
    if (value == 0) return t.subtitlingStyling.positionTop;
    if (value == 100) return t.subtitlingStyling.positionBottom;
    return '$value%';
  }

  String _renderResolutionLabel(SubtitleRenderResolution value) {
    return switch (value) {
      SubtitleRenderResolution.screen => t.subtitlingStyling.renderResolutionScreen,
      SubtitleRenderResolution.video => t.subtitlingStyling.renderResolutionVideo,
      SubtitleRenderResolution.threeQuarter => '¾',
      SubtitleRenderResolution.half => '½',
      SubtitleRenderResolution.third => '⅓',
      SubtitleRenderResolution.quarter => '¼',
    };
  }

  @override
  Widget build(BuildContext context) {
    // Each backend exposes its own text-subtitle placement preference.
    final exoActive = Platform.isAndroid && SettingsService.instance.read(SettingsService.useExoPlayer);
    final groups = <Widget>[
      SettingsGroup(
        title: t.subtitlingStyling.text,
        children: [
          SettingSelectionTile<SubAssOverride>(
            pref: SettingsService.subAssOverride,
            icon: Symbols.subtitles_rounded,
            title: t.subtitlingStyling.assOverride,
            subtitleBuilder: _assOverrideLabel,
            options: SubAssOverride.values.map((v) => DialogOption(value: v, title: _assOverrideLabel(v))).toList(),
          ),
          // Apple avfoundation VO: screen vs video-resolution basis.
          if (Platform.isIOS || Platform.isMacOS)
            SettingSelectionTile<SubtitleRenderResolution>(
              pref: SettingsService.subtitleRenderResolution,
              icon: Symbols.aspect_ratio_rounded,
              title: t.subtitlingStyling.renderResolution,
              subtitleBuilder: _renderResolutionLabel,
              options: const [
                SubtitleRenderResolution.screen,
                SubtitleRenderResolution.video,
              ].map((v) => DialogOption(value: v, title: _renderResolutionLabel(v))).toList(),
            ),
          // Android libass overlay: full or a fractional render scale (perf knob for
          // render-bound low-end TVs; heavy/animated signs raster faster at < 1).
          if (Platform.isAndroid)
            SettingSelectionTile<SubtitleRenderResolution>(
              pref: SettingsService.subtitleRenderResolution,
              icon: Symbols.aspect_ratio_rounded,
              title: t.subtitlingStyling.renderResolution,
              subtitleBuilder: _renderResolutionLabel,
              options: const [
                SubtitleRenderResolution.screen,
                SubtitleRenderResolution.threeQuarter,
                SubtitleRenderResolution.half,
                SubtitleRenderResolution.third,
                SubtitleRenderResolution.quarter,
              ].map((v) => DialogOption(value: v, title: _renderResolutionLabel(v))).toList(),
            ),
          SettingNumberTile(
            pref: SettingsService.subtitleFontSize,
            icon: Symbols.format_size_rounded,
            title: t.subtitlingStyling.fontSize,
            subtitleBuilder: (v) => '$v',
            labelText: t.subtitlingStyling.fontSize,
            suffixText: '',
          ),
          SettingColorTile(
            pref: SettingsService.subtitleTextColor,
            icon: Symbols.format_color_text_rounded,
            title: t.subtitlingStyling.textColor,
          ),
          SettingNumberTile(
            pref: SettingsService.subtitlePosition,
            icon: Symbols.vertical_align_bottom_rounded,
            title: t.subtitlingStyling.position,
            subtitleBuilder: _formatPosition,
            labelText: t.subtitlingStyling.position,
            suffixText: '%',
          ),
          if (!exoActive)
            SettingSwitchTile(
              pref: SettingsService.subtitleUseMargins,
              icon: Symbols.fit_screen_rounded,
              title: t.subtitlingStyling.useMargins,
              subtitle: t.subtitlingStyling.useMarginsDescription,
            ),
          if (exoActive)
            SettingSwitchTile(
              pref: SettingsService.subtitleAnchorToScreen,
              icon: Symbols.fit_screen_rounded,
              title: t.subtitlingStyling.anchorToScreen,
              subtitle: t.subtitlingStyling.anchorToScreenDescription,
            ),
          SettingSwitchTile(
            pref: SettingsService.subtitleBold,
            icon: Symbols.format_bold_rounded,
            title: t.subtitlingStyling.bold,
          ),
          SettingSwitchTile(
            pref: SettingsService.subtitleItalic,
            icon: Symbols.format_italic_rounded,
            title: t.subtitlingStyling.italic,
          ),
        ],
      ),
      SettingsGroup(
        title: t.subtitlingStyling.border,
        children: [
          SettingNumberTile(
            pref: SettingsService.subtitleBorderSize,
            icon: Symbols.border_style_rounded,
            title: t.subtitlingStyling.borderSize,
            subtitleBuilder: (v) => '$v',
            labelText: t.subtitlingStyling.borderSize,
            suffixText: '',
          ),
          SettingColorTile(
            pref: SettingsService.subtitleBorderColor,
            icon: Symbols.border_color_rounded,
            title: t.subtitlingStyling.borderColor,
          ),
        ],
      ),
      SettingsGroup(
        title: t.subtitlingStyling.background,
        children: [
          SettingNumberTile(
            pref: SettingsService.subtitleBackgroundOpacity,
            icon: Symbols.opacity_rounded,
            title: t.subtitlingStyling.backgroundOpacity,
            subtitleBuilder: (v) => '$v%',
            labelText: t.subtitlingStyling.backgroundOpacity,
            suffixText: '%',
          ),
          SettingColorTile(
            pref: SettingsService.subtitleBackgroundColor,
            icon: Symbols.format_color_fill_rounded,
            title: t.subtitlingStyling.backgroundColor,
          ),
        ],
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 720) {
          final previewWidth = (constraints.maxWidth * 0.44).clamp(280.0, 420.0);
          return SettingsPage.slivers(
            title: Text(t.screens.subtitleStyling),
            embedded: embedded,
            slivers: [
              SliverFillRemaining(
                hasScrollBody: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.only(bottom: 24),
                        children: groups,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: previewWidth,
                      child: const Padding(
                        padding: EdgeInsets.fromLTRB(0, 16, 16, 16),
                        child: _SubtitleLivePreview(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return SettingsPage(
          title: Text(t.screens.subtitleStyling),
          embedded: embedded,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: _SubtitleLivePreview(),
            ),
            ...groups,
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }
}

class _SubtitleLivePreview extends StatefulWidget {
  const _SubtitleLivePreview();

  @override
  State<_SubtitleLivePreview> createState() => _SubtitleLivePreviewState();
}

class _SubtitleLivePreviewState extends State<_SubtitleLivePreview> {
  bool _dayScene = false;

  static Color _parseHexColor(String hex, Color fallback) {
    final cleaned = hex.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    } else if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) return Color(value);
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final tTokens = maybeTokens(context);
    final scheme = Theme.of(context).colorScheme;
    final accent = tTokens?.accent ?? scheme.primary;

    return SettingsBuilder(
      prefs: [
        SettingsService.subtitleFontSize,
        SettingsService.subtitleTextColor,
        SettingsService.subtitleBorderSize,
        SettingsService.subtitleBorderColor,
        SettingsService.subtitleBackgroundColor,
        SettingsService.subtitleBackgroundOpacity,
        SettingsService.subtitlePosition,
        SettingsService.subtitleBold,
        SettingsService.subtitleItalic,
        SettingsService.subtitleUseMargins,
        SettingsService.subtitleAnchorToScreen,
      ],
      builder: (context) {
        final svc = SettingsService.instance;
        final fontSize = svc.read(SettingsService.subtitleFontSize);
        final textColor = _parseHexColor(svc.read(SettingsService.subtitleTextColor), Colors.white);
        final borderSize = svc.read(SettingsService.subtitleBorderSize);
        final borderColor = _parseHexColor(svc.read(SettingsService.subtitleBorderColor), Colors.black);
        final bgColor = _parseHexColor(svc.read(SettingsService.subtitleBackgroundColor), Colors.black);
        final bgOpacity = (svc.read(SettingsService.subtitleBackgroundOpacity) / 100.0).clamp(0.0, 1.0);
        final position = svc.read(SettingsService.subtitlePosition);
        final bold = svc.read(SettingsService.subtitleBold);
        final italic = svc.read(SettingsService.subtitleItalic);

        // Map 0..150 to top..bottom inside the 16:9 cinema canvas (100 sits cleanly near bottom).
        final posT = (position / 150.0).clamp(0.0, 1.0);
        final alignY = -0.78 + posT * 1.56;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: LayoutBuilder(
                builder: (context, box) {
                  final scaledFont = (fontSize * (box.maxWidth / 960.0)).clamp(11.0, 32.0);
                  final strokeWidth = (borderSize * 0.65).clamp(0.0, 5.5);
                  final baseStyle = TextStyle(
                    fontSize: scaledFont,
                    height: 1.28,
                    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
                  );

                  return ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: tTokens?.glassBorder ?? scheme.outlineVariant),
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _dayScene
                              ? const [Color(0xFF6B8FAD), Color(0xFF91AFC4), Color(0xFFD7D2C6)]
                              : const [Color(0xFF171D2A), Color(0xFF0E1118), Color(0xFF1A1416)],
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: const Alignment(0.35, -0.3),
                                  radius: 0.95,
                                  colors: [accent.withValues(alpha: 0.18), Colors.transparent],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            left: 12,
                            right: 12,
                            child: Row(
                              children: [
                                V3StatusPill(label: '实时预览', color: accent),
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () => setState(() => _dayScene = !_dayScene),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                    ),
                                    child: Text(
                                      _dayScene ? '日间海湾' : '暗夜剧场',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.45),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                      ),
                                      child: Text(
                                        '${fontSize}px · ${position == 0 ? t.subtitlingStyling.positionTop : (position == 100 ? t.subtitlingStyling.positionBottom : '$position%')} · 底色 ${(bgOpacity * 100).round()}%',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                          color: Colors.white.withValues(alpha: 0.90),
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 36, 16, 12),
                            child: Align(
                              alignment: Alignment(0, alignY),
                              child: Container(
                                padding: bgOpacity > 0
                                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5)
                                    : EdgeInsets.zero,
                                decoration: BoxDecoration(
                                  color: bgOpacity > 0 ? bgColor.withValues(alpha: bgOpacity) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (strokeWidth > 0)
                                      Text(
                                        '星际穿越 · Interstellar\n不要温和地走进那个良夜',
                                        textAlign: TextAlign.center,
                                        style: baseStyle.copyWith(
                                          foreground: Paint()
                                            ..style = PaintingStyle.stroke
                                            ..strokeWidth = strokeWidth
                                            ..color = borderColor,
                                        ),
                                      ),
                                    Text(
                                      '星际穿越 · Interstellar\n不要温和地走进那个良夜',
                                      textAlign: TextAlign.center,
                                      style: baseStyle.copyWith(color: textColor),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '调整左侧任意字幕参数，此处实时同步预览字号、描边、背景与纵向位置',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tTokens?.textMuted ?? scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  onPressed: () async {
                    final s = SettingsService.instance;
                    await Future.wait([
                      s.write(SettingsService.subtitleFontSize, SettingsService.subtitleFontSize.defaultValue),
                      s.write(SettingsService.subtitleTextColor, SettingsService.subtitleTextColor.defaultValue),
                      s.write(SettingsService.subtitleBorderSize, SettingsService.subtitleBorderSize.defaultValue),
                      s.write(SettingsService.subtitleBorderColor, SettingsService.subtitleBorderColor.defaultValue),
                      s.write(SettingsService.subtitleBackgroundColor, SettingsService.subtitleBackgroundColor.defaultValue),
                      s.write(SettingsService.subtitleBackgroundOpacity, SettingsService.subtitleBackgroundOpacity.defaultValue),
                      s.write(SettingsService.subtitlePosition, SettingsService.subtitlePosition.defaultValue),
                      s.write(SettingsService.subtitleBold, SettingsService.subtitleBold.defaultValue),
                      s.write(SettingsService.subtitleItalic, SettingsService.subtitleItalic.defaultValue),
                    ]);
                    if (context.mounted) showAppSnackBar(context, '已恢复默认字幕样式');
                  },
                  child: const Text('恢复默认', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
