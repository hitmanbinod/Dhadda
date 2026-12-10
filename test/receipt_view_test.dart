import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:expense/receipts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late ReceiptStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dhadda-receipt-view-');
    store = ReceiptStore(root);
    await store.ensure();
    ReceiptStore.debugOverride(store);
  });

  tearDown(() async {
    ReceiptStore.debugOverride(null);
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  test('picked bytes are saved as a downscaled JPEG and attachable', () async {
    final source = img.Image(width: 2000, height: 1000);
    img.fill(source, color: img.ColorRgb8(200, 100, 50));
    final bytes = Uint8List.fromList(img.encodeJpg(source));

    final path = await store.savePickedBytes(bytes, prefix: 'gallery');
    expect(File(path).existsSync(), isTrue);

    final decoded = img.decodeJpg(await File(path).readAsBytes());
    expect(decoded, isNotNull);
    expect(decoded!.width, 1600);
    expect(decoded.height, 800);

    final saved = await store.attach('entry-1', [path]);
    expect(saved.single, matches(r'entry-1[\\/]gallery-.*\.jpg'));
    expect(await store.hasFor('entry-1'), isTrue);
  });

  test('every format a camera or gallery pick delivers is accepted', () async {
    final source = img.Image(width: 40, height: 20);
    img.fill(source, color: img.ColorRgb8(10, 120, 200));
    final formats = <String, Uint8List>{
      'jpeg': img.encodeJpg(source),
      'png': img.encodePng(source),
      'gif': img.encodeGif(source),
      'bmp': img.encodeBmp(source),
      // Smallest lossless WebP (1x1), as Android galleries may return WebP.
      'webp': Uint8List.fromList(const [
        0x52,
        0x49,
        0x46,
        0x46,
        0x1a,
        0x00,
        0x00,
        0x00,
        0x57,
        0x45,
        0x42,
        0x50,
        0x56,
        0x50,
        0x38,
        0x4c,
        0x0d,
        0x00,
        0x00,
        0x00,
        0x2f,
        0x00,
        0x00,
        0x00,
        0x10,
        0x07,
        0x10,
        0x11,
        0x11,
        0x88,
        0x88,
        0xfe,
        0x07,
        0x00,
      ]),
    };
    for (final MapEntry(key: name, value: bytes) in formats.entries) {
      final path = await store.savePickedBytes(bytes, prefix: name);
      expect(
        img.decodeJpg(await File(path).readAsBytes()),
        isNotNull,
        reason: '$name must be saved as a JPEG',
      );
    }
    await expectLater(
      store.savePickedBytes(Uint8List.fromList([1, 2, 3, 4]), prefix: 'junk'),
      throwsFormatException,
    );
  });
}
