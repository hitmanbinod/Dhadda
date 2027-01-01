import 'dart:convert';

import '../whats_new.dart';

/// The same APK, gzipped: about half the download. See `update_download.dart`.
typedef PackedApk = ({Uri url, int size, String sha256});

/// A newer version on GitHub, with the one file this phone needs.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.url,
    required this.size,
    required this.sha256,
    this.packed,
    this.notes = const [],
    this.hero,
  });

  /// "1.14.0".
  final String version;
  final Uri url;
  final int size;

  /// Lower-case hex.
  final String sha256;

  /// Null when the release has no gzipped copy; then the APK is downloaded.
  final PackedApk? packed;

  /// What the phone downloads, in bytes.
  int get downloadSize => packed?.size ?? size;

  /// This update as the plain APK, for when the gzipped copy is no good.
  AppUpdate get plain => AppUpdate(
    version: version,
    url: url,
    size: size,
    sha256: sha256,
    notes: notes,
    hero: hero,
  );

  /// What the release says is new; empty when it says nothing readable.
  final List<WhatsNewItem> notes;
  final List<WhatsNewPhone>? hero;

  AppUpdate withNotes(ReleaseNotes notes) => AppUpdate(
    version: version,
    url: url,
    size: size,
    sha256: sha256,
    packed: packed,
    notes: notes.items,
    hero: notes.hero,
  );

  String encode() => jsonEncode({
    'version': version,
    'url': '$url',
    'size': size,
    'sha256': sha256,
    if (packed case final packed?)
      'packed': {
        'url': '${packed.url}',
        'size': packed.size,
        'sha256': packed.sha256,
      },
    ...ReleaseNotes(version: version, items: notes, hero: hero).toJson(),
  });

  static AppUpdate? decode(String text) {
    try {
      final json = jsonDecode(text) as Map<String, Object?>;
      return AppUpdate(
        version: json['version']! as String,
        url: Uri.parse(json['url']! as String),
        size: json['size']! as int,
        sha256: json['sha256']! as String,
        packed: switch (json['packed']) {
          {
            'url': final String url,
            'size': final int size,
            'sha256': final String sha256,
          } =>
            (url: Uri.parse(url), size: size, sha256: sha256),
          _ => null,
        },
      ).withNotes(ReleaseNotes.fromJson(json) ?? ReleaseNotes.none);
    } catch (_) {
      return null;
    }
  }
}

/// A release's own "What's new", the part of its update.json that an update
/// shows. tool/update_manifest.dart writes that file.
class ReleaseNotes {
  const ReleaseNotes({required this.version, required this.items, this.hero});

  static const none = ReleaseNotes(version: '', items: []);

  final String version;
  final List<WhatsNewItem> items;
  final List<WhatsNewPhone>? hero;

  Map<String, Object?> toJson() => {
    'version': version,
    'notes': [for (final item in items) item.toJson()],
    if (hero != null) 'hero': [for (final phone in hero!) phone.toJson()],
  };

  static ReleaseNotes? fromJson(Object? json) {
    if (json is! Map) return null;
    final version = json['version'];
    final notes = json['notes'];
    if (version is! String || notes is! List) return null;
    final hero = json['hero'];
    final phones = [
      if (hero is List)
        for (final phone in hero) ?WhatsNewPhone.fromJson(phone),
    ];
    return ReleaseNotes(
      version: version,
      items: [for (final item in notes.take(3)) ?WhatsNewItem.fromJson(item)],
      hero: phones.length == 3 ? phones : null,
    );
  }
}

/// The latest release's update.json, read for one phone. Null when there is
/// nothing newer than [current] or nothing this phone can use.
///
/// The file only names versions and sizes; where to download from is worked
/// out from [feed], so it can never point Dhadda at another site.
AppUpdate? readRelease(
  Object? json, {
  required Uri feed,
  required String current,
  required List<String> abis,
}) {
  final notes = ReleaseNotes.fromJson(json);
  final files = json is Map ? json['files'] : null;
  // 1.15.0 and older releases list no files.
  if (notes == null || files is! List) return null;
  final version = notes.version;
  if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) return null;
  if (!versionIsBefore(current, version)) return null;

  // The phone's own type first: a third of the size of the all-phones file.
  for (final name in [
    for (final abi in abis) 'dhadda-v$version-$abi.apk',
    'dhadda-v$version.apk',
  ]) {
    for (final file in files) {
      if (file is! Map || file['name'] != name) continue;
      final size = file['size'];
      final sha256 = file['sha256'];
      if (size is! int || size <= 0 || !_isSha256(sha256)) continue;
      // From releases/latest/download/ to this very release's files.
      final url = feed.resolve('../../download/v$version/$name');
      return AppUpdate(
        version: version,
        url: url,
        size: size,
        sha256: sha256 as String,
        packed: switch (file['packed']) {
          {'size': final int packedSize, 'sha256': final String packedSha256}
              when packedSize > 0 &&
                  packedSize < size &&
                  _isSha256(packedSha256) =>
            (
              url: feed.resolve('../../download/v$version/$name.gz'),
              size: packedSize,
              sha256: packedSha256,
            ),
          _ => null,
        },
      ).withNotes(notes);
    }
  }
  return null;
}

bool _isSha256(Object? text) =>
    text is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(text);
