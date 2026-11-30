import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

/// A sender's profile picture, ready for a notification.
abstract interface class PictureSource {
  /// A PNG of the picture cropped to a circle, or null when it cannot be
  /// loaded in time.
  Future<Uint8List?> avatar(String url);
}

class NetworkPictures implements PictureSource {
  NetworkPictures(
    this._client, {
    this.timeout = const Duration(seconds: 3),
    this.maxBytes = 2 << 20,
  });

  final http.Client _client;

  /// The notification waits for its picture this long at most.
  final Duration timeout;
  final int maxBytes;

  static const size = 192;

  /// A larger image could exhaust a background engine's memory to decode.
  static const _maxPixels = 4096 * 4096;
  static const _cached = 32;

  final _cache = <String, Uint8List?>{};

  @override
  Future<Uint8List?> avatar(String url) async {
    if (_cache.containsKey(url)) {
      final cached = _cache.remove(url);
      return _cache[url] = cached;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    final Uint8List? picture;
    try {
      picture = await _load(uri).timeout(timeout);
    } on Object {
      // Unreachable, too large, too slow, or not an image: tried again with
      // the next notification.
      return null;
    }
    _cache[url] = picture;
    if (_cache.length > _cached) _cache.remove(_cache.keys.first);
    return picture;
  }

  Future<Uint8List?> _load(Uri uri) async {
    final response = await _client.send(http.Request('GET', uri));
    if (response.statusCode != 200) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) return null;
    }
    return circle(bytes.takeBytes());
  }
}

/// [encoded] cropped to a circle of [NetworkPictures.size] pixels, as a PNG.
Future<Uint8List?> circle(Uint8List encoded) async {
  const size = NetworkPictures.size;
  final buffer = await ui.ImmutableBuffer.fromUint8List(encoded);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  final (width, height) = (descriptor.width, descriptor.height);
  if (width * height > NetworkPictures._maxPixels) {
    descriptor.dispose();
    buffer.dispose();
    return null;
  }
  // The shorter side to [size], so that the middle square fills the circle.
  final codec = await descriptor.instantiateCodec(
    targetWidth: width <= height ? size : null,
    targetHeight: width <= height ? null : size,
  );
  final image = (await codec.getNextFrame()).image;
  final side = image.width < image.height ? image.width : image.height;
  final source = ui.Rect.fromLTWH(
    (image.width - side) / 2,
    (image.height - side) / 2,
    side.toDouble(),
    side.toDouble(),
  );
  const target = ui.Rect.fromLTWH(0, 0, size + .0, size + .0);
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..clipPath(ui.Path()..addOval(target))
    ..drawImageRect(
      image,
      source,
      target,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final cropped = await recorder.endRecording().toImage(size, size);
  final png = await cropped.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  cropped.dispose();
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return png?.buffer.asUint8List();
}
