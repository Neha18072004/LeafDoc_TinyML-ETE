// Checks that the app prepares photos EXACTLY like training does.
// The expected outputs in test/fixtures/*.expected.rgb were produced by
// box_resize() in train_tiny_model.py (Python) from the same image files.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:leafdoc/preprocess.dart';

Uint8List _fixture(String name) => File('test/fixtures/$name').readAsBytesSync();

void main() {
  test('PNG leaf photo: byte-identical to Python box_resize', () {
    final out = photoToModelInput(_fixture('leaf_256.png'));
    expect(out.length, kInputBytes);
    expect(out, _fixture('leaf_256.expected.rgb'));
  });

  test('non-square 317x213 image: same centre crop + blocks as Python', () {
    expect(photoToModelInput(_fixture('noise_317x213.png')), _fixture('noise_317x213.expected.rgb'));
  });

  test('JPEG photo: within JPEG-decoder rounding of Python', () {
    // Different JPEG decoders may differ by a level or two on some pixels.
    final out = photoToModelInput(_fixture('leaf_256.jpg'));
    final exp = _fixture('leaf_256_jpg.expected.rgb');
    var sumDiff = 0, maxDiff = 0;
    for (var i = 0; i < kInputBytes; i++) {
      final d = (out[i] - exp[i]).abs();
      sumDiff += d;
      if (d > maxDiff) maxDiff = d;
    }
    expect(sumDiff / kInputBytes, lessThan(1.0), reason: 'mean abs diff');
    expect(maxDiff, lessThanOrEqualTo(8));
  });

  test('model input preview encodes as PNG', () {
    final png = modelInputPng(Uint8List(kInputBytes));
    expect(png.sublist(1, 4), 'PNG'.codeUnits);
  });

  test('rejects non-image bytes', () {
    expect(() => photoToModelInput(Uint8List.fromList([1, 2, 3])), throwsFormatException);
  });
}
