// The profile picture editor: the photo follows the finger in every
// direction, zooms around the middle and always fills the circle, and the
// sheet under it never takes the drag.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/account_avatar_sheet.dart';
import 'package:expense/widgets/avatar_photo_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('avatar'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<String> photo(WidgetTester tester, int w, int h) async {
    final path = '${dir.path}/p$w.png';
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawPaint(Paint()..color = const Color(0xFF336699));
      final image = await recorder.endRecording().toImage(w, h);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File(path).writeAsBytesSync(png!.buffer.asUint8List());
    });
    return path;
  }

  Future<ExpenseStore> open(
    WidgetTester tester, {
    String original = '',
    String saved = '',
  }) async {
    tester.view.physicalSize = const Size(393, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    store
      ..avatarStyle = 'photo'
      ..avatarPhotoPath = saved
      ..avatarPhotoOriginalPath = original;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAccountAvatarSheet(context, store),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return store;
  }

  final crop = find.byKey(const Key('avatar-photo-crop'));
  AvatarFraming framing(WidgetTester tester) => tester
      .widget<AvatarPhotoEditor>(find.byType(AvatarPhotoEditor))
      .framing
      .value;

  testWidgets('a tall photo moves up and down unzoomed; the sheet stays', (
    tester,
  ) async {
    // Twice as tall as wide: 90dp to spare above and below.
    await open(tester, original: await photo(tester, 200, 400));
    await tester.ensureVisible(crop);
    await tester.pumpAndSettle();
    final at = tester.getRect(crop);
    await tester.drag(crop, const Offset(30, -40));
    await tester.pumpAndSettle();
    expect(framing(tester), (scale: 1.0, dx: 0.0, dy: -40.0));
    expect(tester.getRect(crop), at, reason: 'the sheet did not scroll');
    await tester.drag(crop, const Offset(0, 80));
    await tester.drag(crop, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(framing(tester).dy, 90, reason: 'stops at the photo\'s edge');
    expect(tester.getRect(crop), at, reason: 'the sheet did not close');
  });

  testWidgets('zoom keeps the middle still and leaves no gap', (tester) async {
    await open(tester, original: await photo(tester, 200, 200));
    await tester.ensureVisible(crop);
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('avatar-zoom-in')));
    }
    await tester.pumpAndSettle();
    expect(framing(tester), (scale: 2.0, dx: -90.0, dy: -90.0));
    await tester.drag(crop, const Offset(-80, -80));
    await tester.drag(crop, const Offset(-80, -80));
    await tester.pumpAndSettle();
    expect(framing(tester), (scale: 2.0, dx: -180.0, dy: -180.0));
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(const Key('avatar-zoom-out')));
    }
    await tester.pumpAndSettle();
    expect(framing(tester), kAvatarUnframed);
  });

  testWidgets('a pinch zooms, and the slider follows it live', (tester) async {
    await open(tester, original: await photo(tester, 200, 200));
    await tester.ensureVisible(crop);
    await tester.pumpAndSettle();
    final c = tester.getCenter(crop);
    final a = await tester.startGesture(c - const Offset(20, 0), pointer: 1);
    final b = await tester.startGesture(c + const Offset(20, 0), pointer: 2);
    await a.moveBy(const Offset(-20, 0));
    await b.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(framing(tester).scale, closeTo(2, 0.01));
    expect(framing(tester).dx, closeTo(-90, 1));
    expect(
      tester.widget<Slider>(find.byKey(const Key('avatar-zoom-slider'))).value,
      closeTo(2, 0.01),
    );
    await a.up();
    await b.up();
  });

  testWidgets('an original Android has cleared falls back to the saved one', (
    tester,
  ) async {
    final saved = await photo(tester, 200, 200);
    await open(tester, original: '${dir.path}/gone.png', saved: saved);
    expect(
      tester.widget<AvatarPhotoEditor>(find.byType(AvatarPhotoEditor)).path,
      saved,
    );
  });

  testWidgets('tapping the empty circle opens the gallery', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'plugins.flutter.io/image_picker',
      (message) async {
        calls.add(const StandardMethodCodec().decodeMethodCall(message).method);
        return const StandardMethodCodec().encodeSuccessEnvelope(null);
      },
    );
    await open(tester);
    expect(find.text('Tap to add a photo'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('avatar-photo-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-photo-add')));
    await tester.pumpAndSettle();
    expect(calls, ['pickImage']);
  });
}
