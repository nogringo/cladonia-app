import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cladonia/delivery/pictures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A [width] by [height] PNG, red on the left half, blue on the right.
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawRect(
      ui.Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
      ui.Paint()..color = const ui.Color(0xffff0000),
    )
    ..drawRect(
      ui.Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
      ui.Paint()..color = const ui.Color(0xff0000ff),
    );
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

Future<ui.Image> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  return (await codec.getNextFrame()).image;
}

Future<int> _pixel(ui.Image image, int x, int y) async {
  final bytes = (await image.toByteData())!;
  return bytes.getUint32((y * image.width + x) * 4);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('crops the middle of a picture to a circle', () async {
    final image = await _decode((await circle(await _png(600, 300)))!);

    expect(
      (image.width, image.height),
      (NetworkPictures.size, NetworkPictures.size),
    );
    // RGBA: transparent outside the circle, both halves inside it.
    expect(await _pixel(image, 2, 2), 0);
    expect(await _pixel(image, 40, 96), 0xff0000ff);
    expect(await _pixel(image, 150, 96), 0x0000ffff);
  });

  test('refuses what is not an image', () async {
    expect(() => circle(Uint8List.fromList([1, 2, 3])), throwsA(anything));
  });

  group('NetworkPictures', () {
    late Uint8List png;
    final asked = <Uri>[];

    setUpAll(() async => png = await _png(64, 64));
    setUp(asked.clear);

    NetworkPictures pictures(
      FutureOr<http.Response> Function(http.Request) answer, {
      Duration timeout = const Duration(seconds: 3),
      int maxBytes = 2 << 20,
    }) => NetworkPictures(
      MockClient((request) async {
        asked.add(request.url);
        return answer(request);
      }),
      timeout: timeout,
      maxBytes: maxBytes,
    );

    test('loads an https picture once', () async {
      final source = pictures((_) => http.Response.bytes(png, 200));

      expect(await source.avatar('https://example.com/a.png'), isNotNull);
      expect(await source.avatar('https://example.com/a.png'), isNotNull);
      expect(asked, hasLength(1));
    });

    test('loads nothing over plain http', () async {
      final source = pictures((_) => http.Response.bytes(png, 200));

      expect(await source.avatar('http://example.com/a.png'), isNull);
      expect(asked, isEmpty);
    });

    test('gives up on a large file, an error or a slow host', () async {
      expect(
        await pictures(
          (_) => http.Response.bytes(png, 200),
          maxBytes: 100,
        ).avatar('https://example.com/a.png'),
        isNull,
      );
      expect(
        await pictures((_) => http.Response('', 404))
            .avatar('https://example.com/a.png'),
        isNull,
      );
      expect(
        await pictures(
          (_) => Completer<http.Response>().future,
          timeout: const Duration(milliseconds: 50),
        ).avatar('https://example.com/a.png'),
        isNull,
      );
    });
  });
}
