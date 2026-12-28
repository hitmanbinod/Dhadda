import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:expense/updates/app_update.dart';
import 'package:expense/version.dart';
import 'package:expense/whats_new.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/update_manifest.dart' show manifestFor;

final _feed = Uri.parse(
  'https://github.com/hitmanbinod/Dhadda/releases/latest/download/update.json',
);

Map<String, Object?> _file(
  String name, {
  Object? size = 31000000,
  Object? sha256 = '',
}) => {'name': name, 'size': size, 'sha256': sha256 == '' ? 'a' * 64 : sha256};

Map<String, Object?> _release(Object? files, {Object? version = '2.0.0'}) => {
  'version': version,
  'notes': [
    {'title': 'Better', 'caption': 'Much better.'},
  ],
  'files': files,
};

void main() {
  AppUpdate? read(
    Object? json, {
    String current = '1.14.0',
    List<String> abis = const ['arm64-v8a', 'armeabi-v7a'],
  }) => readRelease(json, feed: _feed, current: current, abis: abis);

  final all = _release([
    _file('dhadda-v2.0.0.apk', size: 83000000),
    _file('dhadda-v2.0.0-armeabi-v7a.apk', size: 28000000),
    _file('dhadda-v2.0.0-arm64-v8a.apk'),
  ]);

  test('takes the file made for this phone, and the notes', () {
    final found = read(all)!;
    expect(found.version, '2.0.0');
    expect(
      '${found.url}',
      'https://github.com/hitmanbinod/Dhadda/releases/download/v2.0.0/'
          'dhadda-v2.0.0-arm64-v8a.apk',
    );
    expect(found.size, 31000000);
    expect(found.sha256, 'a' * 64);
    expect(found.notes.single.title, 'Better');
  });

  test('falls back to the next type, then the all-phones file', () {
    expect(read(all, abis: ['armeabi-v7a'])!.size, 28000000);
    expect(read(all, abis: ['x86_64'])!.size, 83000000);
  });

  test('nothing for the same or an older one, or a file it cannot read', () {
    expect(read(all, current: '2.0.0'), isNull);
    expect(read(all, current: '2.0.1'), isNull);
    expect(read(_release(const [])), isNull);
    expect(read('not json we know'), isNull);
    expect(read(_release(3)), isNull);
    // What 1.15.0 published: notes, no files.
    expect(read(_release(null)), isNull);
  });

  test('the file cannot name another place, or go without a checksum', () {
    AppUpdate? one(Map<String, Object?> file, {Object? version = '2.0.0'}) =>
        read(_release([file], version: version));
    const name = 'dhadda-v2.0.0.apk';
    expect(one(_file(name)), isNotNull);
    expect(
      one({..._file(name), 'url': 'https://evil.example/$name'})!.url.host,
      'github.com',
    );
    expect(one(_file('https://evil.example/$name')), isNull);
    expect(one(_file('../$name')), isNull);
    expect(one(_file(name), version: '../../x'), isNull);
    expect(one(_file(name), version: '2.0.0-beta'), isNull);
    expect(one(_file(name, sha256: null)), isNull);
    expect(one(_file(name, sha256: 'abc')), isNull);
    expect(one(_file(name, size: 0)), isNull);
  });

  group('the release script', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('dhadda_release'));
    tearDown(() => dir.deleteSync(recursive: true));
    File apk(String name) => File('${dir.path}/$name')..writeAsStringSync(name);

    test('writes what the app reads, for this version', () {
      const all = 'dhadda-v$kAppVersion.apk';
      const arm = 'dhadda-v$kAppVersion-arm64-v8a.apk';
      final json = jsonDecode(
        jsonEncode(manifestFor(kAppVersion, [apk(all), apk(arm)])),
      );
      final update = read(json, current: '1.0.0')!;
      expect(update.version, kAppVersion);
      expect(update.url.path, endsWith('/v$kAppVersion/$arm'));
      expect(update.size, arm.length);
      expect(update.sha256, '${sha256.convert(utf8.encode(arm))}');
      expect(update.notes.map((i) => (i.title, i.caption)), [
        for (final i in kWhatsNew[kAppVersion]!) (i.title, i.caption),
      ]);
      expect(update.hero!.map((p) => p.toJson()), [
        for (final p in kWhatsNewHeroes[kAppVersion]!) p.toJson(),
      ]);
      // 1.14 and 1.15 read only the notes from it.
      expect(ReleaseNotes.fromJson(json)!.version, kAppVersion);
    });

    test('stops without the all-phones file', () {
      expect(
        () => manifestFor(kAppVersion, [
          apk('dhadda-v$kAppVersion-arm64-v8a.apk'),
        ]),
        throwsStateError,
      );
    });
  });

  test('odd notes are left out, never an error', () {
    expect(ReleaseNotes.fromJson(null), isNull);
    expect(ReleaseNotes.fromJson({'version': '2.0.0'}), isNull);
    final notes = ReleaseNotes.fromJson({
      'version': '2.0.0',
      'notes': [
        {'title': 'Good', 'caption': 'Yes.'},
        {'title': 7},
        'text',
      ],
      'hero': [
        {'title': 'Only one', 'rows': 900},
      ],
    })!;
    expect(notes.items.single.title, 'Good');
    expect(notes.hero, isNull);
    expect(WhatsNewPhone.fromJson({'title': 'x', 'rows': 900})!.rows, 8);
  });

  test('a kept update reads back the same; a broken one is dropped', () {
    final update = read(all)!;
    final back = AppUpdate.decode(update.encode())!;
    expect(back.encode(), update.encode());
    expect(back.notes, hasLength(1));
    expect(AppUpdate.decode(''), isNull);
    expect(AppUpdate.decode('{"version":1}'), isNull);
  });
}
