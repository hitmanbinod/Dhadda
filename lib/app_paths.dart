import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

/// Launch argument MainActivity adds with the app's documents folder (the same
/// `getDir("flutter")` path path_provider returns).
const kDocsArgPrefix = '--dhadda-docs=';

String? _launchDocsPath;
Future<Directory>? _docsDir;

/// Reads the documents folder handed over at launch (see `main`). On Android
/// this spares the cold start path_provider's first call, which loads its JNI
/// bindings on the UI thread while the database is waiting for the folder.
void readLaunchArgs(List<String> args) {
  for (final a in args) {
    if (a.startsWith(kDocsArgPrefix) && a.length > kDocsArgPrefix.length) {
      _launchDocsPath = a.substring(kDocsArgPrefix.length);
    }
  }
}

/// The app's documents folder, looked up once per process: from the launch
/// argument when there is one, otherwise from path_provider. A failed lookup is
/// not kept, so the next call asks again.
Future<Directory> appDocumentsDir() {
  final launched = _launchDocsPath;
  if (launched != null) {
    return _docsDir ??= Future<Directory>.value(Directory(launched));
  }
  final cached = _docsDir;
  if (cached != null) return cached;
  final lookup = getApplicationDocumentsDirectory();
  _docsDir = lookup;
  lookup.then<void>((_) {}, onError: (Object _) {
    if (identical(_docsDir, lookup)) _docsDir = null;
  });
  return lookup;
}

/// Test-only: the next lookup asks again, so each test has its own folder.
@visibleForTesting
void debugForgetDocsDir() => _docsDir = null;

/// Where a backup waits, inside the app's own cache, until it is copied to the
/// chosen place. "Erase all" empties it too.
const kBackupCacheFolder = 'backup';
