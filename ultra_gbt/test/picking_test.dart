import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_gbt/device/picking.dart';

import 'fakes.dart';

Matcher refuses(String reason) => throwsA(
  isA<FileRefused>().having(
    (refused) => refused.message,
    'message',
    contains(reason),
  ),
);

void main() {
  test('a PDF is known by what is in it, not by its name', () {
    expect(somePdf('no extension').mimeType, 'application/pdf');
    expect(
      () => checkPdf('letter.pdf', utf8.encode('<html>')),
      refuses('not a PDF'),
    );
  });

  test('a photo too', () {
    expect(checkPhoto('IMG_1', onePixel).mimeType, 'image/png');
    expect(
      () => checkPhoto('cartoon.gif', utf8.encode('GIF89a')),
      refuses('JPEG, PNG or WebP'),
    );
  });

  test('files over 20 MB are refused', () {
    expect(
      () => checkPdf('big.pdf', Uint8List(maxFileSize + 1)),
      refuses('over 20 MB'),
    );
  });
}
