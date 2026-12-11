import 'dart:io';
import 'dart:typed_data';

import 'package:expense/receipts.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/receipt_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  Uint8List jpg(int width, int height) =>
      img.encodeJpg(img.Image(width: width, height: height));

  test('preview keeps the whole photo at its own aspect ratio', () {
    final tall = decodeReceiptPreview(jpg(900, 2000))!;
    expect(tall.height, ReceiptPreviewCache.targetPx);
    expect(tall.width, 450);

    final small = decodeReceiptPreview(jpg(40, 20))!;
    expect((small.width, small.height), (40, 20));

    expect(decodeReceiptPreview(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('strip boxes follow the photo and never exceed the screen', () {
    const height = DesignTokens.formReceiptPreviewHeight;
    expect(ReceiptStrip.sizeFor(3, 4, 372), const Size(height * 0.75, height));

    final wide = ReceiptStrip.sizeFor(2000, 1000, 372);
    expect(wide, const Size(372, 186));

    final roll = ReceiptStrip.sizeFor(100, 2000, 372);
    expect(roll.width, DesignTokens.formReceiptTap);
    expect(roll.height, height);
  });

  testWidgets('nothing is drawn until a photo\'s shape is known', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: ReceiptStrip(
            paths: const ['a.jpg'],
            store: null,
            onView: (_) {},
            onRemove: (_) {},
          ),
        ),
      ),
    );
    expect(
      tester.widget<Visibility>(find.byType(Visibility)).visible,
      isFalse,
    );
  });

  testWidgets('every receipt has the shared delete badge', (tester) async {
    final removed = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: ReceiptStrip(
            // Missing files: the load ends, and a placeholder shows.
            paths: [
              for (final name in ['a', 'b'])
                '${Directory.systemTemp.path}/dhadda-missing-$name.jpg',
            ],
            store: null,
            onView: (_) {},
            onRemove: removed.add,
          ),
        ),
      ),
    );

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < 2; i++) {
      expect(
        tester.getSize(find.byKey(Key('receipt-remove-$i'))),
        const Size.square(DesignTokens.formCategoryBadgeSize),
      );
    }
    await tester.tap(find.byKey(const Key('receipt-remove-1')));
    expect(removed, [1]);
  });
}
