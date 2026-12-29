// Shared by the tests that draw screens in the app's themes: the real fonts,
// and pictures to look at when SHOTS names a folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// `flutter test --dart-define=SHOTS=<folder>` writes the pictures there.
const kShots = String.fromEnvironment('SHOTS');

Future<void> _load(String family, List<File> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    final bytes = file.readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

/// The app's fonts, the material icons, and Roboto for "Phone font".
Future<void> loadAppFonts() async {
  for (final (family, file) in const [
    ('Google Sans', 'GoogleSans'),
    ('Nunito', 'Nunito'),
    ('Source Serif 4', 'SourceSerif4'),
  ]) {
    await _load(family, [
      for (final weight in const ['Regular', 'Medium', 'SemiBold', 'Bold'])
        File('assets/fonts/$file-$weight.ttf'),
    ]);
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  await _load('Roboto', [
    for (final file in dir.listSync().whereType<File>())
      if (file.path.toLowerCase().contains('roboto-')) file,
  ]);
  await _load('MaterialIcons', [
    File('${dir.path}/materialicons-regular.otf'),
  ]);
}

/// Writes what the [RepaintBoundary] with [key] shows.
Future<void> shoot(WidgetTester tester, Key key, String name) async {
  if (kShots.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$kShots/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}
