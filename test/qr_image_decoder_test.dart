import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:horceracing_ticket_qr_reader/qr_image_decoder.dart';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

void main() {
  test('decodes two QR codes placed side by side', () {
    const left = 'LEFTQR1234567890';
    const right = 'RIGHTQR0987654321';
    final bytes = _sideBySidePng(left, right);

    expect(QrImageDecoder.decodeBytes(bytes), containsAll([left, right]));
  });

  test('returns empty list for an image without QR codes', () {
    final image = img.Image(width: 64, height: 64);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    final bytes = Uint8List.fromList(img.encodePng(image));

    expect(QrImageDecoder.decodeBytes(bytes), isEmpty);
  });
}

Uint8List _sideBySidePng(String left, String right) {
  final leftImage = _qrImage(left);
  final rightImage = _qrImage(right);
  final height = leftImage.height > rightImage.height
      ? leftImage.height
      : rightImage.height;
  final combined = img.Image(
    width: leftImage.width + rightImage.width + 16,
    height: height,
  );
  img.fill(combined, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(combined, leftImage);
  img.compositeImage(combined, rightImage, dstX: leftImage.width + 16);
  return Uint8List.fromList(img.encodePng(combined));
}

img.Image _qrImage(String content) {
  final qr = Encoder.encode(content, ErrorCorrectionLevel.m);
  final matrix = qr.matrix!;
  const scale = 6;
  const quiet = 4;
  final size = (matrix.width + quiet * 2) * scale;
  final image = img.Image(width: size, height: size);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  for (var y = 0; y < matrix.height; y++) {
    for (var x = 0; x < matrix.width; x++) {
      if (matrix.get(x, y) == 0) continue;
      img.fillRect(
        image,
        x1: (x + quiet) * scale,
        y1: (y + quiet) * scale,
        x2: (x + quiet + 1) * scale - 1,
        y2: (y + quiet + 1) * scale - 1,
        color: img.ColorRgb8(0, 0, 0),
      );
    }
  }
  return image;
}
