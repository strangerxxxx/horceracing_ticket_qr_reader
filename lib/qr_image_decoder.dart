import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

/// 画像バイトからQR文字列を取り出す（Windows / Linux 向けの純Dart実装）。
class QrImageDecoder {
  static const _maxSide = 1600;

  static List<String> decodeBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return const [];

    final prepared = _downscale(decoded);
    final found = <String>[];

    void collect(img.Image source) {
      for (final value in _decodeRegions(source)) {
        if (found.contains(value)) continue;
        found.add(value);
      }
    }

    collect(prepared);
    if (found.length >= 2) return found.take(2).toList();

    return found;
  }

  static img.Image _downscale(img.Image source) {
    if (source.width <= _maxSide && source.height <= _maxSide) {
      return source;
    }
    if (source.width >= source.height) {
      return img.copyResize(source, width: _maxSide);
    }
    return img.copyResize(source, height: _maxSide);
  }

  static Iterable<String> _decodeRegions(img.Image source) sync* {
    final regions = <img.Image>[source];
    if (source.width >= 40) {
      final half = source.width ~/ 2;
      regions.add(
        img.copyCrop(source, x: 0, y: 0, width: half, height: source.height),
      );
      regions.add(
        img.copyCrop(
          source,
          x: half,
          y: 0,
          width: source.width - half,
          height: source.height,
        ),
      );
    }
    if (source.height >= 40) {
      final half = source.height ~/ 2;
      regions.add(
        img.copyCrop(source, x: 0, y: 0, width: source.width, height: half),
      );
      regions.add(
        img.copyCrop(
          source,
          x: 0,
          y: half,
          width: source.width,
          height: source.height - half,
        ),
      );
    }

    final seen = <String>{};
    for (final region in regions) {
      final value = _decodeOne(region);
      if (value == null || !seen.add(value)) continue;
      yield value;
    }
  }

  static String? _decodeOne(img.Image source) {
    try {
      final pixels = Int32List(source.width * source.height);
      var i = 0;
      for (final pixel in source) {
        pixels[i++] =
            (pixel.r.toInt() << 16) | (pixel.g.toInt() << 8) | pixel.b.toInt();
      }
      final bitmap = BinaryBitmap(
        HybridBinarizer(
          RGBLuminanceSource(source.width, source.height, pixels),
        ),
      );
      return QRCodeReader().decode(bitmap).text;
    } on Object {
      return null;
    }
  }
}
