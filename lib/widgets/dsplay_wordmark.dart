import 'package:flutter/material.dart';

/// All-caps DSplay brand wordmark.
///
/// `DS` is painted in [color] (or the ambient foreground when null) and `PLAY`
/// is painted with the brand gradient `#FFE2A8 → #FFAE34 → #FF6B00`, clipped to
/// the glyphs — matching the promo site navbar (`Navbar.tsx` +
/// `.text-gradient-brand`).
///
/// Body/prose copy should keep rendering `DSplay`; this widget is only for the
/// brand lockup.
class DSplayWordmark extends StatelessWidget {
  const DSplayWordmark({super.key, this.fontSize = 16, this.color, this.style});

  /// Size of the shared text style for both halves.
  final double fontSize;

  /// Color of the `DS` half. When null, falls back to [style]'s color, then the
  /// ambient [DefaultTextStyle], then the theme foreground.
  final Color? color;

  /// Optional base text style. The wordmark always forces weight, tracking and
  /// [fontSize] on top of it so both halves stay aligned.
  final TextStyle? style;

  /// `.text-gradient-brand` colors from the promo site's dark navbar.
  static const List<Color> _gradientColorsOnDark = <Color>[Color(0xFFFFE2A8), Color(0xFFFFAE34), Color(0xFFFF6B00)];

  /// The same direction on a light surface. The site's stops drop to about
  /// 1.3–2.9∶1 against white, which erases the `PLAY` half on the light
  /// themes; these stay above 4.5∶1 while keeping the amber-to-orange ramp.
  static const List<Color> _gradientColorsOnLight = <Color>[Color(0xFFC2410C), Color(0xFFB45309), Color(0xFF9A3412)];

  static const List<double> _gradientStops = <double>[0.0, 0.45, 1.0];

  /// CSS `linear-gradient(125deg, …)` points down-right; alignments keep that
  /// same direction vector so the light stop sits top-left of the text.
  static const Alignment _gradientBegin = Alignment(-0.8192, -0.5736);
  static const Alignment _gradientEnd = Alignment(0.8192, 0.5736);

  @override
  Widget build(BuildContext context) {
    final ambient = DefaultTextStyle.of(context);
    final resolvedStyle = (style ?? ambient.style).copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.3,
      color: color ?? style?.color ?? ambient.style.color ?? Theme.of(context).colorScheme.onSurface,
    );
    // Pick the ramp from the surface the wordmark actually sits on rather than
    // the app theme: the auth hero stays dark even when the app is light.
    final onDarkSurface = resolvedStyle.color!.computeLuminance() > 0.5;
    final gradientColors = onDarkSurface ? _gradientColorsOnDark : _gradientColorsOnLight;

    return Semantics(
      label: 'DSPLAY',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Text('DS', style: resolvedStyle, maxLines: 1, softWrap: false),
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (Rect bounds) => LinearGradient(
                begin: _gradientBegin,
                end: _gradientEnd,
                colors: gradientColors,
                stops: _gradientStops,
              ).createShader(bounds),
              child: Text('PLAY', style: resolvedStyle, maxLines: 1, softWrap: false),
            ),
          ],
        ),
      ),
    );
  }
}
