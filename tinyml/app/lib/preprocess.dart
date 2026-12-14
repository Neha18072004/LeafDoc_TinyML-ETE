// Turns a phone photo into the exact 64×64 RGB input the model expects.
//
// This MUST match training (box_resize() in train_tiny_model.py) byte for
// byte, otherwise the ESP32 sees images that look different from the ones the
// model learned from. test/preprocess_test.dart checks that it does.
//
//   1. decode the JPEG/PNG and apply the EXIF rotation (phone photos are
//      often stored sideways with a "rotate me" flag)
//   2. crop the centre square (the leaf should be in the middle of the photo)
//   3. shrink to 64×64 by averaging blocks of pixels ("box" / area resize)
//
// The result is 64·64·3 = 12,288 bytes: row by row, R,G,B for each pixel —
// exactly what the ESP32 firmware's POST /predict expects.

import 'dart:typed_data';

import 'package:image/image.dart' as img;

const int kModelSize = 64;
const int kInputBytes = kModelSize * kModelSize * 3;

/// Decodes an image file and returns the 12,288-byte model input.
/// Throws a [FormatException] if the bytes are not an image.
Uint8List photoToModelInput(Uint8List fileBytes) {
  var image = img.decodeImage(fileBytes);
  if (image == null) throw const FormatException('Not an image the app can read');
  image = img.bakeOrientation(image); // apply the EXIF rotation
  if (image.format != img.Format.uint8 || image.numChannels != 3) {
    image = image.convert(format: img.Format.uint8, numChannels: 3);
  }
  final rgb = image.getBytes(order: img.ChannelOrder.rgb);
  return boxResize(rgb, image.width, image.height);
}

/// Centre-square crop + box-average resize of a raw RGB buffer.
/// Each output pixel is the integer mean of the source pixels in its block;
/// block edges are `i * side ~/ 64`, the same integer maths as Python.
Uint8List boxResize(Uint8List rgb, int width, int height, {int size = kModelSize}) {
  final side = width < height ? width : height;
  final xOff = (width - side) ~/ 2, yOff = (height - side) ~/ 2;
  final out = Uint8List(size * size * 3);
  for (var oy = 0; oy < size; oy++) {
    final y0 = yOff + oy * side ~/ size;
    var y1 = yOff + (oy + 1) * side ~/ size;
    if (y1 <= y0) y1 = y0 + 1; // photos smaller than 64 px: repeat pixels
    for (var ox = 0; ox < size; ox++) {
      final x0 = xOff + ox * side ~/ size;
      var x1 = xOff + (ox + 1) * side ~/ size;
      if (x1 <= x0) x1 = x0 + 1;
      var r = 0, g = 0, b = 0;
      for (var y = y0; y < y1; y++) {
        var i = (y * width + x0) * 3;
        for (var x = x0; x < x1; x++, i += 3) {
          r += rgb[i];
          g += rgb[i + 1];
          b += rgb[i + 2];
        }
      }
      final n = (y1 - y0) * (x1 - x0);
      final o = (oy * size + ox) * 3;
      out[o] = r ~/ n;
      out[o + 1] = g ~/ n;
      out[o + 2] = b ~/ n;
    }
  }
  return out;
}

/// PNG of the 64×64 model input, to show "what the model saw" in the app.
Uint8List modelInputPng(Uint8List rgb) =>
    img.encodePng(img.Image.fromBytes(width: kModelSize, height: kModelSize, bytes: rgb.buffer, numChannels: 3));
