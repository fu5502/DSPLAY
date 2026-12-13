import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

typedef LogoBytesLoader = Future<Uint8List?> Function(String url);

/// Bounds of the pixels that actually carry a mark, ignoring the transparent
/// margin that logo libraries pad their PNGs with.
({int left, int top, int width, int height})? alphaBounds(
  Uint8List rgba, {
  required int width,
  required int height,
  int threshold = 8,
}) {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4) return null;
  var minX = width;
  var minY = height;
  var maxX = -1;
  var maxY = -1;
  for (var y = 0; y < height; y++) {
    final row = y * width * 4;
    for (var x = 0; x < width; x++) {
      if (rgba[row + x * 4 + 3] <= threshold) continue;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  }
  if (maxX < minX || maxY < minY) return null;
  return (left: minX, top: minY, width: maxX - minX + 1, height: maxY - minY + 1);
}

final Map<String, Future<Uint8List?>> _pending = <String, Future<Uint8List?>>{};
final Map<String, Uint8List> _trimmed = <String, Uint8List>{};
final Set<String> _missing = <String>{};

/// Downloads [url] through the app's image cache, crops the transparent margin
/// and returns PNG bytes. Returns null when the image cannot be fetched or
/// decoded; the result is memoized for the session so a channel card that
/// scrolls back into view does not download the logo again.
Future<Uint8List?> loadTrimmedLogoBytes(String url) {
  final cached = _trimmed[url];
  if (cached != null) return Future<Uint8List?>.value(cached);
  if (_missing.contains(url)) return Future<Uint8List?>.value(null);
  final inFlight = _pending[url];
  if (inFlight != null) return inFlight;

  final future = _load(url).then((result) {
    _pending.remove(url);
    final bytes = result.bytes;
    if (bytes == null) {
      // Only a definitive answer is worth remembering: a network hiccup while
      // the VPN is still coming up must not hide this channel's logo for the
      // rest of the run.
      if (result.definitive) _missing.add(url);
    } else {
      if (_trimmed.length >= 240) _trimmed.remove(_trimmed.keys.first);
      _trimmed[url] = bytes;
    }
    return bytes;
  });
  _pending[url] = future;
  return future;
}

/// [definitive] separates "this URL has no logo" (404, corrupt or fully
/// transparent image) from "we could not reach it this time".
Future<({Uint8List? bytes, bool definitive})> _load(String url) async {
  final fetched = await _download(url);
  final original = fetched.bytes;
  if (original == null) return fetched;
  // Null here means the bytes did not decode into a visible mark (corrupt or
  // fully transparent), so the caller is better served by the monogram.
  return (bytes: await cropLogoMargin(original), definitive: true);
}

Future<({Uint8List? bytes, bool definitive})> _download(String url) async {
  try {
    // Share the cache (and its disk files) with every other image in the app.
    final response = await CachedNetworkImageProvider.defaultCacheManager.getFileStream(url).first;
    if (response is! FileInfo) return (bytes: null, definitive: false);
    if (response.statusCode == 404 || response.statusCode == 410) {
      return (bytes: null, definitive: true);
    }
    if (response.statusCode != 200) return (bytes: null, definitive: false);
    return (bytes: await response.file.readAsBytes(), definitive: false);
  } on HttpExceptionWithStatus catch (e) {
    return (bytes: null, definitive: e.statusCode == 404 || e.statusCode == 410);
  } catch (_) {
    return (bytes: null, definitive: false);
  }
}

/// Crops the transparent margin around the visible mark in a PNG and returns
/// the re-encoded result, or the input bytes when there is nothing to trim.
/// Null means the image carries no visible pixels.
Future<Uint8List?> cropLogoMargin(Uint8List bytes) async {
  ui.Image? image;
  try {
    // A card shows the logo at a few hundred logical pixels; capping the decode
    // keeps a multi-megapixel provider logo from allocating its full size.
    image = await _decodeCapped(bytes);
    if (image == null) return null;
    final bounds = await _contentBounds(bytes, image);
    if (bounds == null) return null;
    if (bounds.left == 0 &&
        bounds.top == 0 &&
        bounds.width == image.width &&
        bounds.height == image.height) {
      // Already tight; re-encoding would only lose quality.
      return bytes;
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(
        bounds.left.toDouble(),
        bounds.top.toDouble(),
        bounds.width.toDouble(),
        bounds.height.toDouble(),
      ),
      Rect.fromLTWH(0, 0, bounds.width.toDouble(), bounds.height.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    try {
      final cropped = await picture.toImage(bounds.width, bounds.height);
      try {
        final png = await cropped.toByteData(format: ui.ImageByteFormat.png);
        return png?.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        cropped.dispose();
      }
    } finally {
      picture.dispose();
    }
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
  }
}

/// Wide enough for a card at 3x, small enough that decoding a huge source does
/// not allocate a full-size RGBA buffer.
const int _maxCropWidth = 1024;

Future<ui.Image?> _decode(Uint8List bytes, {int? targetWidth}) async {
  ui.Codec? codec;
  try {
    codec = await ui.instantiateImageCodec(bytes, targetWidth: targetWidth);
    final frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  } finally {
    codec?.dispose();
  }
}

/// Decodes at the intrinsic width when the source is small, capped at
/// [_maxCropWidth] when it is not, so the codec never upscales.
Future<ui.Image?> _decodeCapped(Uint8List bytes) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    codec = await descriptor.instantiateCodec(targetWidth: math.min(descriptor.width, _maxCropWidth));
    final frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// Scans a small decode of the image instead of the full one: a logo's margin
/// is uniform, so a 128px-wide copy finds the same edges without walking
/// hundreds of thousands of pixels for every card that scrolls into view.
Future<({int left, int top, int width, int height})?> _contentBounds(Uint8List bytes, ui.Image full) async {
  final thumb = await _decode(bytes, targetWidth: math.min(full.width, 128));
  if (thumb == null) return null;
  try {
    final data = await thumb.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final bounds = alphaBounds(data.buffer.asUint8List(), width: thumb.width, height: thumb.height);
    if (bounds == null) return null;

    // A downscaled copy can lose a one-pixel antialiased stroke; grow the
    // bounds by a thumbnail pixel before mapping them back.
    final scaleX = full.width / thumb.width;
    final scaleY = full.height / thumb.height;
    final left = ((bounds.left - 1) * scaleX).floor().clamp(0, full.width);
    final top = ((bounds.top - 1) * scaleY).floor().clamp(0, full.height);
    final right = ((bounds.left + bounds.width + 1) * scaleX).ceil().clamp(0, full.width);
    final bottom = ((bounds.top + bounds.height + 1) * scaleY).ceil().clamp(0, full.height);
    if (right <= left || bottom <= top) return null;
    return (left: left, top: top, width: right - left, height: bottom - top);
  } finally {
    thumb.dispose();
  }
}

/// Shows the first logo in [urls] that loads, trimmed so every channel's mark
/// occupies the same visual height, and falls back to [fallback] when none do.
class TrimmedLogoImage extends StatefulWidget {
  const TrimmedLogoImage({
    super.key,
    required this.urls,
    required this.fallback,
    this.loader,
  });

  final List<String> urls;
  final Widget fallback;
  final LogoBytesLoader? loader;

  @override
  State<TrimmedLogoImage> createState() => _TrimmedLogoImageState();
}

class _TrimmedLogoImageState extends State<TrimmedLogoImage> {
  Uint8List? _bytes;
  int _token = 0;
  Timer? _deadline;

  @override
  void initState() {
    super.initState();
    unawaited(_resolve());
  }

  @override
  void didUpdateWidget(TrimmedLogoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.urls, widget.urls)) {
      _bytes = null;
      unawaited(_resolve());
    }
  }

  @override
  void dispose() {
    // Also keeps a stalled download from leaving a timer behind after the card
    // is gone (and keeps widget tests free of pending timers).
    _deadline?.cancel();
    _deadline = null;
    _token++;
    super.dispose();
  }

  Future<void> _resolve() async {
    final token = ++_token;
    final loader = widget.loader ?? loadTrimmedLogoBytes;
    for (final url in widget.urls) {
      Uint8List? bytes;
      // A stalled host must not pin the card on the badge forever or keep the
      // later candidates from being tried. A manually tracked timer can be
      // cancelled on dispose, which `Future.timeout` cannot.
      final gate = Completer<Uint8List?>();
      _deadline?.cancel();
      _deadline = Timer(const Duration(seconds: 8), () {
        if (!gate.isCompleted) gate.complete(null);
      });
      unawaited(
        loader(url).then(
          (value) {
            if (!gate.isCompleted) gate.complete(value);
          },
          onError: (Object _) {
            if (!gate.isCompleted) gate.complete(null);
          },
        ),
      );
      try {
        bytes = await gate.future;
      } finally {
        _deadline?.cancel();
        _deadline = null;
      }
      if (!mounted || token != _token) return;
      if (bytes != null) {
        setState(() => _bytes = bytes);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) return widget.fallback;
    return Image.memory(
      bytes,
      fit: BoxFit.contain,
      alignment: Alignment.center,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
  }
}
