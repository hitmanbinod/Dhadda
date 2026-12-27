// Writes update.json for a release: what its What's new card says, so the
// version people have now can show it before they update. CI runs it on a tag:
//   dart run tool/update_manifest.dart <out-file> [version]
// Fails when the version has no notes, or the tag and the app disagree.
import 'dart:convert';
import 'dart:io';

import 'package:expense/updates/app_update.dart';
import 'package:expense/whats_new.dart';

Map<String, Object?> manifestFor(String version) {
  final items = whatsNewFor(version);
  if (items == null) throw StateError('No What’s new for $version');
  return ReleaseNotes(
    version: version,
    items: items,
    hero: kWhatsNewHeroes[version],
  ).toJson();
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
  if (!File(
    'lib/version.dart',
  ).readAsStringSync().contains("kAppVersion = '$built'")) {
    stderr.writeln('kAppVersion in lib/version.dart is not $built');
    exit(1);
  }
  File(args.first)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(jsonEncode(manifestFor(built)));
  stdout.writeln('update.json for $built');
}
