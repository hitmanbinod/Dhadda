import 'dart:convert';

import '../whats_new.dart';

/// A newer version on GitHub, with the one file this phone needs.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.url,
    required this.size,
    required this.sha256,
    this.notes = const [],
    this.hero,
  });

  /// "1.14.0".
  final String version;
  final Uri url;
  final int size;

  /// Lower-case hex.
  final String sha256;

  /// What the release says is new; empty when it says nothing readable.
  final List<WhatsNewItem> notes;
  final List<WhatsNewPhone>? hero;

  AppUpdate withNotes(ReleaseNotes notes) => AppUpdate(
    version: version,
    url: url,
    size: size,
    sha256: sha256,
    notes: notes.items,
    hero: notes.hero,
  );

  String encode() => jsonEncode({
    'version': version,
    'url': '$url',
    'size': size,
    'sha256': sha256,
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
      ).withNotes(ReleaseNotes.fromJson(json) ?? ReleaseNotes.none);
    } catch (_) {
      return null;
    }
  }
}

/// A release's own "What's new", written to update.json by
/// tool/update_manifest.dart.
class ReleaseNotes {
  const ReleaseNotes({required this.version, required this.items, this.hero});

  static const none = ReleaseNotes(version: '', items: []);
  static const fileName = 'update.json';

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
      items: [
        for (final item in notes.take(3)) ?WhatsNewItem.fromJson(item),
      ],
      hero: phones.length == 3 ? phones : null,
    );
  }
}

/// GitHub's answer for the latest release, read for one phone: the update and
/// where its notes are. Null when there is nothing newer than [current] or
/// nothing this phone can use.
({AppUpdate update, Uri? notes})? readRelease(
  Object? json, {
  required String current,
  required List<String> abis,
  bool Function(Uri) trusted = isGitHubDownload,
}) {
  if (json is! Map) return null;
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  final list = json['assets'];
  if (tag is! String || list is! List) return null;
  final version = tag.startsWith('v') ? tag.substring(1) : tag;
  if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) return null;
  if (!versionIsBefore(current, version)) return null;

  final assets = <String, Map<dynamic, dynamic>>{
    for (final asset in list)
      if (asset is Map && asset['name'] is String)
        asset['name'] as String: asset,
  };
  Uri? link(Map<dynamic, dynamic>? asset) {
    final url = Uri.tryParse('${asset?['browser_download_url']}');
    return url != null && trusted(url) ? url : null;
  }

  // The phone's own type first: a third of the size of the all-phones file.
  for (final name in [
    for (final abi in abis) 'dhadda-v$version-$abi.apk',
    'dhadda-v$version.apk',
  ]) {
    final asset = assets[name];
    final url = link(asset);
    final size = asset?['size'];
    final digest = RegExp(
      r'^sha256:([0-9a-f]{64})$',
    ).firstMatch('${asset?['digest']}');
    if (url == null || size is! int || size <= 0 || digest == null) continue;
    return (
      update: AppUpdate(
        version: version,
        url: url,
        size: size,
        sha256: digest.group(1)!,
      ),
      notes: link(assets[ReleaseNotes.fileName]),
    );
  }
  return null;
}

/// Only Dhadda's own release files, and only over https.
bool isGitHubDownload(Uri url) =>
    url.scheme == 'https' &&
    url.host == 'github.com' &&
    url.path.toLowerCase().startsWith(
      '/hitmanbinod/dhadda/releases/download/',
    );
