import 'dart:io';

import 'package:expense/sync/lan_host.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

/// The app carries its icon once and serves it as the computer page's logo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the page logo is the app icon, byte for byte', () {
    expect(
      File('webapp/assets/logo.png').readAsBytesSync(),
      File('assets/icon/app_icon.png').readAsBytesSync(),
    );
  });

  test('every file of the page is in the app', () async {
    final files = Directory('webapp')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.replaceAll(r'\', '/'))
        .toList();
    expect(files, contains('webapp/assets/logo.png'));
    for (final name in files) {
      final data = await rootBundle.load(lanAssetKey(name));
      expect(data.lengthInBytes, File(name).lengthSync(), reason: name);
    }
  });
}
