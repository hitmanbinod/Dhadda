// Receipt photos live ONLY in app-private files. Never in the database and
// never in sync payloads; a backup the user exports carries copies while
// "Include receipts" is on (`sync/backup_receipts.dart`). This service owns
// their layout and lifecycle; the native side only writes shrunken JPEGs into
// `incoming`.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier, compute, kIsWeb;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'sync/permissions.dart';

/// A stored receipt, for a backup being written.
typedef ReceiptFile = ({String entryId, String name, String path});

/// A receipt read from a backup file; [data] is base64.
typedef BackupReceipt = ({String entryId, String name, String data});

class ReceiptStore {
  ReceiptStore(this.root);

  /// Injectable for tests. Production uses `await ReceiptStore.create()`.
  final Directory root;

  /// Test-only seam so cleanup paths can be exercised against a temp folder
  /// without a device. Never set in production code.
  static ReceiptStore? _override;
  static void debugOverride(ReceiptStore? store) {
    _override = store;
    _indexLoad = null;
    entriesWithReceipts.value = const {};
  }

  /// Ids of entries that have at least one receipt file. Loaded once from
  /// disk by [ensureIndex] and kept current by [attach], [removeOne],
  /// [removeEntry], [cleanOrphans] and [clearAll], so list rows can show the
  /// receipt mark without touching the file system while scrolling.
  static final ValueNotifier<Set<String>> entriesWithReceipts =
      ValueNotifier<Set<String>>(const {});
  static Future<void>? _indexLoad;

  /// Starts the one-time disk scan behind [entriesWithReceipts].
  static Future<void> ensureIndex() => _indexLoad ??= _loadIndex();

  static Future<void> _loadIndex() async {
    if (kIsWeb) return;
    try {
      final store = await create();
      if (!await store.root.exists()) return;
      final ids = <String>{};
      await for (final entity in store.root.list()) {
        if (entity is! Directory || entity.path == store.incoming().path) {
          continue;
        }
        if (await entity.list().any((_) => true)) {
          ids.add(p.basename(entity.path));
        }
      }
      if (ids.isEmpty) return;
      // Merge: an attach that finished during the scan is already marked.
      entriesWithReceipts.value = {...entriesWithReceipts.value, ...ids};
    } catch (_) {}
  }

  static void _mark(String entryId, bool hasReceipt) {
    final current = entriesWithReceipts.value;
    if (current.contains(entryId) == hasReceipt) return;
    entriesWithReceipts.value = hasReceipt
        ? {...current, entryId}
        : ({...current}..remove(entryId));
  }

  static Future<ReceiptStore> create() async {
    final injected = _override;
    if (injected != null) return injected;
    // Web has no path_provider implementation and receipts are native-only.
    if (kIsWeb) return ReceiptStore(Directory('receipts'));
    try {
      final dir = await appDocumentsDir();
      return ReceiptStore(Directory(p.join(dir.path, 'receipts')));
    } catch (_) {
      return ReceiptStore(Directory('receipts'));
    }
  }

  Directory incoming() => Directory(p.join(root.path, 'incoming'));

  Directory forEntry(String entryId) => Directory(p.join(root.path, entryId));

  Future<void> ensure() async {
    if (kIsWeb) return;
    await root.create(recursive: true);
    await incoming().create(recursive: true);
  }

  /// Moves freshly captured files from `incoming` under the saved entry id.
  Future<List<String>> attach(String entryId, Iterable<String> incomingPaths) async {
    if (kIsWeb) return const [];
    await ensure();
    final target = forEntry(entryId);
    await target.create(recursive: true);
    final saved = <String>[];
    for (final path in incomingPaths) {
      final source = File(path);
      if (!await source.exists()) continue;
      final dest = File(p.join(target.path, p.basename(path)));
      await source.copy(dest.path);
      await source.delete();
      saved.add(p.relative(dest.path, from: root.path));
    }
    if (saved.isNotEmpty) _mark(entryId, true);
    return saved;
  }

  /// Saves a picked photo as an app-private JPEG (long edge <= 1600, q80,
  /// no EXIF) and returns the absolute `incoming` path ready for [attach].
  /// Decoding/resizing runs on a background isolate so the form never
  /// decodes a full-resolution image on the UI thread.
  Future<String> savePickedBytes(
    Uint8List bytes, {
    required String prefix,
  }) async {
    final encoded = await compute(_shrinkReceiptBytes, bytes);
    if (encoded == null) throw const FormatException('Could not read photo');
    await ensure();
    final file = File(
      p.join(
        incoming().path,
        '$prefix-${DateTime.now().microsecondsSinceEpoch}.jpg',
      ),
    );
    await file.writeAsBytes(encoded);
    return file.path;
  }

  Future<List<String>> forEntryPaths(String entryId) async {
    if (kIsWeb) return const [];
    final dir = forEntry(entryId);
    if (!await dir.exists()) return [];
    return [
      for (final f in dir.listSync().whereType<File>())
        p.relative(f.path, from: root.path),
    ]..sort();
  }

  /// Every stored receipt of [entryIds]. Photos waiting for Undo are left out.
  Future<List<ReceiptFile>> filesFor(Set<String> entryIds) async {
    if (kIsWeb || !await root.exists()) return const [];
    final files = <ReceiptFile>[];
    await for (final dir in root.list()) {
      if (dir is! Directory || dir.path == incoming().path) continue;
      final entryId = p.basename(dir.path);
      if (!entryIds.contains(entryId)) continue;
      await for (final file in dir.list()) {
        if (file is! File) continue;
        files.add((
          entryId: entryId,
          name: p.basename(file.path),
          path: file.path,
        ));
      }
    }
    return files;
  }

  /// Puts photos from a backup back under their entries and returns how many
  /// were added. A photo already here stays as it is. The file is not
  /// trusted: only photos, only for [liveEntryIds], only inside [root].
  Future<int> restore(
    Iterable<BackupReceipt> receipts,
    Set<String> liveEntryIds,
  ) async {
    if (kIsWeb) return 0;
    await ensure();
    var added = 0;
    for (final r in receipts) {
      if (!liveEntryIds.contains(r.entryId)) continue;
      if (!_isPlainName(r.entryId) || !_isPlainName(r.name)) continue;
      final dir = forEntry(r.entryId);
      if (dir.path == incoming().path) continue;
      final file = File(p.join(dir.path, r.name));
      if (await file.exists()) continue;
      final Uint8List bytes;
      try {
        bytes = base64Decode(r.data);
      } on FormatException {
        continue;
      }
      if (_photoDecoder(bytes) == null) continue;
      // Written aside first, so a full disk never leaves half a photo.
      final part = File(p.join(incoming().path, 'restore-${r.name}'));
      await part.writeAsBytes(bytes);
      await dir.create(recursive: true);
      await part.rename(file.path);
      _mark(r.entryId, true);
      added++;
    }
    return added;
  }

  static bool _isPlainName(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains(RegExp(r'[/\\\x00]'));

  Future<bool> hasFor(String entryId) async {
    if (kIsWeb) return false;
    final dir = forEntry(entryId);
    if (!await dir.exists()) return false;
    return await dir.list().any((_) => true);
  }

  Future<void> removeOne(String relativePath) async {
    if (kIsWeb) return;
    try {
      await File(p.join(root.path, relativePath)).delete();
    } catch (_) {}
    if (p.isRelative(relativePath)) {
      final entryId = p.split(relativePath).first;
      _mark(entryId, await hasFor(entryId));
    }
  }

  /// Takes stored receipts off their entry while Undo is still on offer. The
  /// files wait in `incoming`, which the startup pass empties, so nothing is
  /// left behind if the app closes first.
  Future<({Future<void> Function() restore, Future<void> Function() purge})>
      discard(Iterable<String> relativePaths) async {
    final moved = <({String from, String to})>[];
    final ids = <String>{};
    if (!kIsWeb) {
      await ensure();
      for (final path in relativePaths) {
        final from = p.join(root.path, path);
        final to = p.join(
          incoming().path,
          'undo-${DateTime.now().microsecondsSinceEpoch}-${p.basename(path)}',
        );
        try {
          await File(from).rename(to);
        } catch (_) {
          continue;
        }
        moved.add((from: from, to: to));
        ids.add(p.split(path).first);
      }
      for (final id in ids) {
        _mark(id, await hasFor(id));
      }
    }
    return (
      restore: () async {
        for (final file in moved) {
          try {
            await File(file.from).parent.create(recursive: true);
            await File(file.to).rename(file.from);
          } catch (_) {}
        }
        for (final id in ids) {
          _mark(id, await hasFor(id));
        }
      },
      purge: () => cleanupCapturedPaths([for (final f in moved) f.to]),
    );
  }

  Future<void> removeEntry(String entryId) async {
    if (kIsWeb) return;
    try {
      await forEntry(entryId).delete(recursive: true);
    } catch (_) {}
    _mark(entryId, false);
  }

  /// Deletes files for entries that no longer exist (permanent delete, sync
  /// removal, undo/erase) plus stale incoming captures on app start.
  ///
  /// An empty [liveEntryIds] is far more likely a store that has not loaded
  /// than a user with no entries, so no entry folder is deleted then; stale
  /// incoming captures are still cleared.
  Future<int> cleanOrphans(Set<String> liveEntryIds) async {
    if (kIsWeb) return 0;
    await ensure();
    var removed = 0;
    for (final d in root.listSync().whereType<Directory>()) {
      if (d.path == incoming().path) continue;
      if (liveEntryIds.isEmpty) continue;
      if (!liveEntryIds.contains(p.basename(d.path))) {
        await d.delete(recursive: true);
        _mark(p.basename(d.path), false);
        removed++;
      }
    }
    for (final f in incoming().listSync().whereType<File>()) {
      await f.delete();
      removed++;
    }
    return removed;
  }

  Future<void> clearAll() async {
    if (kIsWeb) return;
    try {
      await root.delete(recursive: true);
    } catch (_) {}
    entriesWithReceipts.value = const {};
    await ensure();
  }

  Future<({int count, int bytes})> usage() async {
    if (kIsWeb) return (count: 0, bytes: 0);
    if (!await root.exists()) return (count: 0, bytes: 0);
    var count = 0;
    var bytes = 0;
    for (final f in root.listSync(recursive: true).whereType<File>()) {
      count++;
      bytes += await f.length();
    }
    return (count: count, bytes: bytes);
  }
}

/// The decoder for a format a camera or gallery pick can deliver, or null.
/// Naming them (instead of `img.decodeImage`, which tries every format the
/// package knows) keeps TIFF/PSD/EXR/PVR/TGA/ICO/PNM decoders out of the app
/// binary.
img.Decoder? _photoDecoder(Uint8List bytes) {
  for (final decoder in <img.Decoder>[
    img.JpegDecoder(),
    img.PngDecoder(),
    img.WebPDecoder(),
    img.GifDecoder(),
    img.BmpDecoder(),
  ]) {
    if (decoder.isValidFile(bytes)) return decoder;
  }
  return null;
}

img.Image? _decodePhoto(Uint8List bytes) => _photoDecoder(bytes)?.decode(bytes);

/// Decode -> downscale -> re-encode as JPEG on a background isolate. Re-encoding
/// drops EXIF/location metadata; the UI only ever handles the small result.
Uint8List? _shrinkReceiptBytes(Uint8List bytes) {
  final decoded = _decodePhoto(bytes);
  if (decoded == null) return null;
  img.Image output = decoded;
  final longest = math.max(decoded.width, decoded.height);
  if (longest > 1600) {
    final scale = 1600 / longest;
    output = img.copyResize(
      decoded,
      width: (decoded.width * scale).round(),
      height: (decoded.height * scale).round(),
    );
  }
  return Uint8List.fromList(img.encodeJpg(output, quality: 80));
}

/// Native captures arrive as absolute paths in `incoming`; stored receipt
/// paths are relative to the receipts root.
bool isCapturedReceiptPath(String path) => p.isAbsolute(path);

/// Pure diff between the paths an entry had when an edit opened and the
/// paths the user is leaving with. Captures still in `incoming` must be
/// attached on save; removed stored paths must be deleted on save.
({List<String> captured, List<String> removed}) planReceiptChanges(
  Iterable<String> original,
  Iterable<String> current,
) {
  final before = original.toSet();
  final after = current.toSet();
  return (
    captured: current
        .where((path) => !before.contains(path) && isCapturedReceiptPath(path))
        .toList(),
    removed: original.where((path) => !after.contains(path)).toList(),
  );
}

/// Deletes receipt folders for ids that were present before an operation but
/// are no longer live. Idempotent, and never touches a live entry's files.
Future<void> cleanupRemovedReceipts(
  Iterable<String> beforeIds,
  Set<String> liveIds, {
  ReceiptStore? store,
}) async {
  final receipts = store ?? await ReceiptStore.create();
  for (final id in beforeIds) {
    if (liveIds.contains(id)) continue;
    await receipts.removeEntry(id);
  }
}

/// Deletes captures that were never attached (edit cancelled/dismissed).
Future<void> cleanupCapturedPaths(Iterable<String> paths) async {
  if (kIsWeb) return;
  for (final path in paths) {
    try {
      await File(path).delete();
    } catch (_) {}
  }
}

/// Resolves a stored relative path or a freshly captured absolute path to a
/// file. Shared by the form thumbnails and the details screen.
File receiptFileFor(String path, ReceiptStore? store) => File(
      isCapturedReceiptPath(path)
          ? path
          : (store == null ? path : p.join(store.root.path, path)),
    );

/// Asks for camera permission at most once per process. The result is cached;
/// the system photo picker needs no storage permission at all.
class ReceiptCameraPermission {
  static bool? _granted;

  static Future<void> ensureOnce() async {
    if (_granted != null) return;
    _granted = await Permissions.ensureCamera();
  }
}

/// An uncropped, screen-sized copy of a receipt and its pixel size, so the
/// preview can be laid out at the photo's own aspect ratio.
typedef ReceiptPreview = ({Uint8List bytes, int width, int height});

/// Decoded previews live only in memory. Full-resolution pixels are never
/// handed to the form: decoding and downsampling happen on a background
/// isolate and the result is cached by path.
class ReceiptPreviewCache {
  static final Map<String, ReceiptPreview> _cache = {};
  static const int _maxEntries = 24;

  /// Long edge in pixels: sharp at the 300dp preview height on a 3x screen.
  static const int targetPx = 1000;

  /// An already decoded preview, so it can be drawn on the first frame.
  static ReceiptPreview? peek(String path) => _cache[path];

  static Future<ReceiptPreview?> load(
    String path, {
    ReceiptStore? store,
  }) async {
    final cached = _cache[path];
    if (cached != null) return cached;
    final file = receiptFileFor(path, store);
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final preview = await compute(decodeReceiptPreview, bytes);
      if (preview == null) return null;
      if (_cache.length >= _maxEntries) _cache.remove(_cache.keys.first);
      _cache[path] = preview;
      return preview;
    } catch (_) {
      return null;
    }
  }
}

/// Downscales without cropping: the aspect ratio of the photo is kept.
ReceiptPreview? decodeReceiptPreview(Uint8List bytes) {
  final decoded = _decodePhoto(bytes);
  if (decoded == null) return null;
  img.Image output = img.bakeOrientation(decoded);
  final longest = math.max(output.width, output.height);
  if (longest > ReceiptPreviewCache.targetPx) {
    final scale = ReceiptPreviewCache.targetPx / longest;
    output = img.copyResize(
      output,
      width: (output.width * scale).round(),
      height: (output.height * scale).round(),
      interpolation: img.Interpolation.average,
    );
  }
  return (
    bytes: Uint8List.fromList(img.encodeJpg(output, quality: 85)),
    width: output.width,
    height: output.height,
  );
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
