import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:expense/security.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Golden images are recorded on Windows (the maintainer's machine). Linux
/// draws text edges slightly differently, so the same screen differs by
/// 1-8% of its pixels there. On any other platform the golden comparison is
/// skipped (and says so once); CI checks the goldens in its Windows job.
/// Set `DHADDA_STRICT_GOLDENS=1` to compare anyway.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  PinVault.hashInline = true;
  // The app's own icons, so pictures show them and not empty boxes.
  final icons = File('assets/fonts/DhaddaIcons.ttf').readAsBytesSync();
  await (FontLoader('DhaddaIcons')
        ..addFont(Future.value(ByteData.sublistView(icons))))
      .load();
  final strict =
      Platform.isWindows ||
      Platform.environment['DHADDA_STRICT_GOLDENS'] == '1';
  final local = goldenFileComparator;
  if (!strict && local is LocalFileComparator) {
    goldenFileComparator = _WindowsOnlyComparator(local);
  }
  await testMain();
}

class _WindowsOnlyComparator extends GoldenFileComparator {
  _WindowsOnlyComparator(this._inner);

  final LocalFileComparator _inner;
  static bool _told = false;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    if (!_told) {
      _told = true;
      stderr.writeln(
        'Golden images are compared on Windows only; skipped here '
        '(set DHADDA_STRICT_GOLDENS=1 to compare).',
      );
    }
    return true;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) =>
      _inner.update(golden, imageBytes);

  @override
  Uri getTestUri(Uri key, int? version) => _inner.getTestUri(key, version);
}
