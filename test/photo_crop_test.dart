// Cropping a QR card: the whole picture shows first, zooming and dragging
// choose the part to keep, and that part is cut from the picture's own pixels.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/qr_cards.dart';
import 'package:expense/screens/qr_card_editor_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/photo_crop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tall screenshot, 200 x 400, with a red 100 x 100 square in the middle.
Future<Uint8List> _screenshot() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawPaint(Paint()..color = const Color(0xFF0000FF))
    ..drawRect(
      const Rect.fromLTWH(50, 150, 100, 100),
      Paint()..color = const Color(0xFFFF0000),
    );
  final image = await recorder.endRecording().toImage(200, 400);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

Future<(int, int, Set<int>)> _read(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!.buffer.asUint32List();
  return (image.width, image.height, data.toSet());
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('the empty picture box follows the theme, ${brightness.name}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          home: QrCardEditorScreen(store: ExpenseStore()),
        ),
      );
      final pick = find.byKey(const Key('qr-card-pick-image'));
      final colors = AppColors.of(tester.element(pick));
      final box = tester.widget<Container>(
        find
            .ancestor(
              of: find.descendant(
                of: pick,
                matching: find.byIcon(AppIcons.addPhoto),
              ),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((box.decoration! as BoxDecoration).color, colors.field);
      expect(colors.field, isNot(colors.card));
    });
  }

  test('the square maps to the pixels it shows', () {
    Rect rect(PhotoFraming f) => containCropRect(200, 400, f, 240);
    expect(rect(kUnframed), const Rect.fromLTWH(0, 0, 200, 400));
    // Four times, around the middle: 400 / 4 = 100 pixels a side.
    expect(
      rect((scale: 4, dx: -360, dy: -360)),
      const Rect.fromLTWH(50, 150, 100, 100),
    );
  });

  testWidgets('the cut keeps every pixel and nothing else', (tester) async {
    await tester.runAsync(() async {
      final cut = await cropContained(await _screenshot(), (
        scale: 4,
        dx: -360,
        dy: -360,
      ), 240);
      final (w, h, colours) = await _read(cut);
      expect((w, h), (100, 100));
      expect(colours, hasLength(1), reason: 'only the red square');
    });
  });

  testWidgets('a saved card can be cropped, and only when zoomed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('qr');
    addTearDown(() {
      QrCardStore.debugOverride(null);
      dir.deleteSync(recursive: true);
    });
    SharedPreferences.setMockInitialValues({});
    QrCardStore.debugOverride(QrCardStore(dir));
    final store = ExpenseStore();
    final picture = await tester.runAsync(_screenshot);

    // The store's own work runs on the test's clock, its files on the real one.
    // A busy computer can take long to write them: then wait for [done].
    Future<void> settle([bool Function()? done]) async {
      for (var i = 0; i < 400; i++) {
        if (i >= 20 && (done == null || done())) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump();
      }
    }

    unawaited(store.load());
    await settle();
    unawaited(
      store.addQrCard(
        label: 'Savings',
        holder: '',
        maskedRef: '',
        picture: (image: picture!, original: null, framing: null),
      ),
    );
    await settle();
    final first = store.qrCards.single.imagePath;

    Future<void> open() async {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: QrCardEditorScreen(store: store, card: store.qrCards.single),
        ),
      );
      await settle();
    }

    PhotoFraming framing() =>
        tester.widget<PhotoCrop>(find.byType(PhotoCrop)).framing.value;

    // Saved untouched: the same file.
    await open();
    expect(framing(), kUnframed);
    expect(find.text('Change image'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle();
    expect(store.qrCards.single.imagePath, first);

    // Zoomed in: a new, smaller file, and the old one is gone.
    await open();
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const Key('qr-zoom-in')));
      await tester.pump();
    }
    expect(framing().scale, 4);
    // Dragged far off, the picture still fills the square.
    await tester.drag(
      find.byKey(const Key('qr-photo-crop')),
      const Offset(0, 5000),
    );
    await tester.pump();
    expect(framing().dy, 0);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Save'));
    await settle(
      () =>
          store.qrCards.single.imagePath != first && !File(first).existsSync(),
    );
    final cropped = store.qrCards.single.imagePath;
    expect(cropped, isNot(first));
    expect(File(first).existsSync(), isFalse);
    await tester.runAsync(() async {
      final (w, h, _) = await _read(File(cropped).readAsBytesSync());
      expect((w, h), (100, 100));
    });

    // Opened again: the whole picture, framed as it was cropped.
    await open();
    expect(framing().scale, 4);
    expect(framing().dy, closeTo(0, 0.01));
    await tester.tap(find.text('Save'));
    await settle();
    expect(store.qrCards.single.imagePath, cropped, reason: 'nothing changed');

    // Zoomed back out, all of it is there again.
    await open();
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byKey(const Key('qr-zoom-out')));
      await tester.pump();
    }
    expect(framing().scale, 1);
    await tester.tap(find.text('Save'));
    await settle(() => dir.listSync().length == 1);
    expect(File(store.qrCards.single.imagePath).readAsBytesSync(), picture);
    // One picture is left: the cropped one, its original and its framing went.
    expect(dir.listSync(), hasLength(1));

    // Deleting a cropped card takes its original with it.
    final plain = store.qrCards.single.imagePath;
    await open();
    await tester.tap(find.byKey(const Key('qr-zoom-in')));
    await tester.pump();
    await tester.tap(find.text('Save'));
    // Three files are there for a moment during the save too: old, new, original.
    await settle(
      () =>
          store.qrCards.single.imagePath != plain &&
          !File(plain).existsSync() &&
          dir.listSync().length == 3,
    );
    expect(dir.listSync(), hasLength(3));
    unawaited(store.deleteQrCard(store.qrCards.single.id));
    await settle(() => dir.listSync().isEmpty);
    expect(dir.listSync(), isEmpty);
  });
}
