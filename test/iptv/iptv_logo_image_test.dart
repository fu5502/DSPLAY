import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dsplay/iptv/iptv_logo_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 2x2 red PNG; enough for [Image.memory] to decode in a widget test.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAFUlEQVR4nGP8z8Dwn4GBgYEJRIAwAB8XAgICR7MUAAAAAElFTkSuQmCC',
);

Uint8List _rgba(int width, int height, Map<(int, int), int> alphas) {
  final bytes = Uint8List(width * height * 4);
  for (final entry in alphas.entries) {
    final (x, y) = entry.key;
    bytes[(y * width + x) * 4 + 3] = entry.value;
  }
  return bytes;
}

Future<Uint8List> _pngWithMark(int width, int height, Rect mark) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(mark, Paint()..color = const Color(0xFFFF0000));
  final image = await recorder.endRecording().toImage(width, height);
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

Future<({int width, int height})> _dimensions(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      return (width: image.width, height: image.height);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

void main() {
  group('alphaBounds', () {
    test('ignores a fully transparent image', () {
      expect(alphaBounds(_rgba(4, 4, const {}), width: 4, height: 4), isNull);
    });

    test('finds a single visible pixel', () {
      expect(
        alphaBounds(_rgba(4, 4, const {(1, 2): 255}), width: 4, height: 4),
        (left: 1, top: 2, width: 1, height: 1),
      );
    });

    test('returns the block that carries the mark, without its padding', () {
      final bytes = _rgba(5, 5, const {
        (1, 1): 200,
        (2, 1): 200,
        (1, 2): 200,
        (2, 2): 200,
      });

      expect(alphaBounds(bytes, width: 5, height: 5), (left: 1, top: 1, width: 2, height: 2));
    });

    test('treats near-transparent pixels as padding', () {
      expect(
        alphaBounds(_rgba(3, 3, const {(0, 0): 5}), width: 3, height: 3),
        isNull,
      );
    });

    test('rejects a buffer shorter than its declared size', () {
      expect(alphaBounds(Uint8List(8), width: 4, height: 4), isNull);
    });

    test('walks a non-square buffer with the correct row stride', () {
      expect(
        alphaBounds(_rgba(6, 3, const {(4, 2): 255}), width: 6, height: 3),
        (left: 4, top: 2, width: 1, height: 1),
      );
    });
  });

  group('cropLogoMargin', () {
    // Image decoding and encoding are real async work; runAsync keeps the
    // fake clock of the widget tester out of the way.
    testWidgets('trims the transparent padding around a mark', (tester) async {
      final source = await tester.runAsync(
        () => _pngWithMark(100, 100, const Rect.fromLTWH(30, 40, 40, 20)),
      );

      final cropped = await tester.runAsync(() => cropLogoMargin(source!));
      expect(cropped, isNotNull);
      final size = await tester.runAsync(() => _dimensions(cropped!));
      expect(size!.width, closeTo(40, 2));
      expect(size.height, closeTo(20, 2));
    });

    testWidgets('trims a large source from its downscaled bounds', (tester) async {
      // Wider than the 128px scan copy, with different padding on each axis, so
      // the thumbnail-to-source mapping is exercised instead of a 1:1 crop.
      final source = await tester.runAsync(
        () => _pngWithMark(400, 250, const Rect.fromLTWH(60, 30, 200, 100)),
      );

      final cropped = await tester.runAsync(() => cropLogoMargin(source!));
      expect(cropped, isNotNull);
      final size = await tester.runAsync(() => _dimensions(cropped!));
      expect(size!.width, closeTo(200, 10));
      expect(size.height, closeTo(100, 10));
    });

    testWidgets('keeps already-tight bytes untouched', (tester) async {
      final source = await tester.runAsync(
        () => _pngWithMark(20, 20, const Rect.fromLTWH(0, 0, 20, 20)),
      );

      expect(await tester.runAsync(() => cropLogoMargin(source!)), same(source));
    });

    testWidgets('rejects a fully transparent image', (tester) async {
      final source = await tester.runAsync(() => _pngWithMark(20, 20, Rect.zero));

      expect(await tester.runAsync(() => cropLogoMargin(source!)), isNull);
    });
  });

  group('TrimmedLogoImage', () {
    testWidgets('tries each URL in order and shows the first that loads', (tester) async {
      final requested = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 120,
              height: 60,
              child: TrimmedLogoImage(
                urls: const ['https://example.com/a.png', 'https://example.com/b.png'],
                fallback: const Text('fallback'),
                loader: (url) async {
                  requested.add(url);
                  return url.endsWith('b.png') ? _png : null;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requested, ['https://example.com/a.png', 'https://example.com/b.png']);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('fallback'), findsNothing);
    });

    testWidgets('keeps the fallback when no candidate loads', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 120,
              height: 60,
              child: TrimmedLogoImage(
                urls: const ['https://example.com/a.png'],
                fallback: const Text('fallback'),
                loader: (_) async => null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsNothing);
      expect(find.text('fallback'), findsOneWidget);
    });

    testWidgets('reloads when the channel changes', (tester) async {
      final requested = <String>[];
      Widget build(List<String> urls) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 60,
            child: TrimmedLogoImage(
              urls: urls,
              fallback: const Text('fallback'),
              loader: (url) async {
                requested.add(url);
                return url.endsWith('b.png') ? _png : null;
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(const ['https://example.com/a.png']));
      await tester.pumpAndSettle();
      expect(find.text('fallback'), findsOneWidget);

      await tester.pumpWidget(build(const ['https://example.com/b.png']));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(requested, ['https://example.com/a.png', 'https://example.com/b.png']);
    });

    testWidgets('ignores a result that lands after the channel changed', (tester) async {
      final slow = Completer<Uint8List?>();
      final lateBytes = Uint8List.fromList(_png);
      final fastBytes = Uint8List.fromList(_png);

      Widget build(List<String> urls, LogoBytesLoader loader) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            height: 60,
            child: TrimmedLogoImage(
              urls: urls,
              fallback: const Text('fallback'),
              loader: loader,
            ),
          ),
        ),
      );

      await tester.pumpWidget(
        build(const ['https://example.com/slow.png'], (_) => slow.future),
      );
      await tester.pump();

      await tester.pumpWidget(
        build(const ['https://example.com/fast.png'], (_) async => fastBytes),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);

      slow.complete(lateBytes);
      await tester.pumpAndSettle();

      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as MemoryImage).bytes, same(fastBytes));
    });
  });
}
