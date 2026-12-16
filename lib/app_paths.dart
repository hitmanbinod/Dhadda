import 'dart:io';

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
/// argument when there is one, otherwise from path_provider.
Future<Directory> appDocumentsDir() {
  final launched = _launchDocsPath;
  return _docsDir ??= launched != null
      ? Future<Directory>.value(Directory(launched))
      : getApplicationDocumentsDirectory();
}
