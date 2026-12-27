import 'package:expense/updates/app_update.dart';
import 'package:expense/version.dart';
import 'package:expense/whats_new.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/update_manifest.dart' show manifestFor;

const _base = 'https://github.com/hitmanbinod/Dhadda/releases/download';

Map<String, Object?> _asset(
  String name, {
  String? url,
  Object? digest = '',
  Object? size = 31000000,
}) => {
  'name': name,
  'size': size,
  'digest': digest == '' ? 'sha256:${'a' * 64}' : digest,
  'browser_download_url': url ?? '$_base/v2.0.0/$name',
};

Map<String, Object?> _release(
  List<Object?> assets, {
  Object? tag = 'v2.0.0',
  bool draft = false,
  bool prerelease = false,
}) => {
  'tag_name': tag,
  'draft': draft,
  'prerelease': prerelease,
  'assets': assets,
};

void main() {
  const abis = ['arm64-v8a', 'armeabi-v7a'];
  final all = [
    _asset('dhadda-v2.0.0.apk', size: 83000000),
    _asset('dhadda-v2.0.0-armeabi-v7a.apk', size: 28000000),
    _asset('dhadda-v2.0.0-arm64-v8a.apk'),
    _asset('update.json'),
  ];

  test('takes the file made for this phone, and the notes', () {
    final found = readRelease(_release(all), current: '1.14.0', abis: abis)!;
    expect(found.update.version, '2.0.0');
    expect(found.update.url.path, endsWith('dhadda-v2.0.0-arm64-v8a.apk'));
    expect(found.update.size, 31000000);
    expect(found.update.sha256, 'a' * 64);
    expect(found.notes!.path, endsWith('update.json'));
  });

  test('falls back to the next type, then the all-phones file', () {
    AppUpdate pick(List<String> abis) =>
        readRelease(_release(all), current: '1.14.0', abis: abis)!.update;
    expect(pick(['armeabi-v7a']).size, 28000000);
    expect(pick(['x86_64']).size, 83000000);
  });

  test('nothing for the same, an older, a draft or a test release', () {
    Object? read(Object? json, [String current = '1.14.0']) =>
        readRelease(json, current: current, abis: abis);
    expect(read(_release(all), '2.0.0'), isNull);
    expect(read(_release(all), '2.0.1'), isNull);
    expect(read(_release(all, draft: true)), isNull);
    expect(read(_release(all, prerelease: true)), isNull);
    expect(read(_release(all, tag: 'v2.0.0-beta')), isNull);
    expect(read(_release(all, tag: '../../x')), isNull);
    expect(read(_release([])), isNull);
    expect(read('not json we know'), isNull);
    expect(read({'tag_name': 'v2.0.0', 'assets': 3}), isNull);
  });

  test('refuses files from elsewhere, over http, or without a hash', () {
    Object? one(Map<String, Object?> asset) =>
        readRelease(_release([asset]), current: '1.14.0', abis: abis);
    const name = 'dhadda-v2.0.0.apk';
    expect(one(_asset(name)), isNotNull);
    expect(one(_asset(name, url: 'https://evil.example/$name')), isNull);
    expect(
      one(_asset(name, url: 'http://github.com/hitmanbinod/Dhadda/'
          'releases/download/v2.0.0/$name')),
      isNull,
    );
    expect(
      one(_asset(name, url: 'https://github.com/someone/else/'
          'releases/download/v2.0.0/$name')),
      isNull,
    );
    expect(one(_asset(name, digest: null)), isNull);
    expect(one(_asset(name, digest: 'md5:abc')), isNull);
    expect(one(_asset(name, size: 0)), isNull);
  });

  test('the release file says what this version’s card says', () {
    final json = manifestFor(kAppVersion);
    final notes = ReleaseNotes.fromJson(json)!;
    expect(notes.version, kAppVersion);
    expect(notes.items.map((i) => (i.title, i.caption)), [
      for (final i in kWhatsNew[kAppVersion]!) (i.title, i.caption),
    ]);
    expect(notes.hero!.map((p) => p.toJson()), [
      for (final p in kWhatsNewHeroes[kAppVersion]!) p.toJson(),
    ]);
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
    final update = readRelease(
      _release(all),
      current: '1.14.0',
      abis: abis,
    )!.update.withNotes(ReleaseNotes.fromJson(manifestFor(kAppVersion))!);
    final back = AppUpdate.decode(update.encode())!;
    expect(back.encode(), update.encode());
    expect(back.notes, hasLength(3));
    expect(AppUpdate.decode(''), isNull);
    expect(AppUpdate.decode('{"version":1}'), isNull);
  });
}
