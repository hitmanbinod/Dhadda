// Writes update.json for a release: its files with sizes and checksums, which is
// how Dhadda finds an update, and what its What's new card says, so the version
// people have now can show it before they update. CI runs it for a new version, once the
// release's APKs are beside it:
//   dart run tool/update_manifest.dart <out-file> [version]
// Fails when the version has no notes, the tag and the app disagree, or there
// is no all-phones APK.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:expense/updates/app_update.dart';
import 'package:expense/whats_new.dart';

Map<String, Object?> manifestFor(String version, List<File> apks) {
  final items = whatsNewFor(version);
  if (items == null) throw StateError('No What’s new for $version');
  final files = [
    for (final apk in apks)
      {
        'name': apk.uri.pathSegments.last,
        'size': apk.lengthSync(),
        'sha256': '${sha256.convert(apk.readAsBytesSync())}',
        'packed': ?_packed(apk),
      },
  ];
  if (!files.any((f) => f['name'] == 'dhadda-v$version.apk')) {
    throw StateError('dhadda-v$version.apk is not beside update.json');
  }
  return {
    ...ReleaseNotes(
      version: version,
      items: items,
      hero: kWhatsNewHeroes[version],
    ).toJson(),
    'files': files,
  };
}

/// The gzipped copy beside [apk] (`x.apk.gz`), about half the download for
/// versions that know it; older ones read only the APK. Fails when it does not
/// unpack to that very APK.
Map<String, Object?>? _packed(File apk) {
  final file = File('${apk.path}.gz');
  if (!file.existsSync()) return null;
  final bytes = file.readAsBytesSync();
  if (sha256.convert(gzip.decode(bytes)) !=
      sha256.convert(apk.readAsBytesSync())) {
    throw StateError('${file.path} is not ${apk.path}');
  }
  return {'size': bytes.length, 'sha256': '${sha256.convert(bytes)}'};
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: update_manifest.dart <out-file> [version]');
    exit(64);
  }
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final built = RegExp(
    r'^version: (\d+\.\d+\.\d+)\+\d+\s*$',
    multiLine: true,
  ).firstMatch(pubspec)?.group(1);
  final version = args.length > 1 ? args[1].replaceFirst('v', '') : built;
  if (built == null || version != built) {
    stderr.writeln('pubspec.yaml is $built, not $version');
    exit(1);
  }
  // An app that thinks it is older than its file would offer itself forever.
  if (!File('lib/version.dart')
      .readAsStringSync()
      .contains("kAppVersion = '$built'")) {
    stderr.writeln('kAppVersion in lib/version.dart is not $built');
    exit(1);
  }
  final out = File(args.first).absolute;
  final apks = [
    for (final entry in out.parent.listSync())
      if (entry is File && entry.path.endsWith('.apk')) entry,
  ]..sort((a, b) => a.path.compareTo(b.path));
  out.writeAsStringSync(jsonEncode(manifestFor(built, apks)));
  stdout.writeln('update.json for $built, ${apks.length} files');
}
