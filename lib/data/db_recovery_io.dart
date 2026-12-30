// Native (Android/desktop) database file recovery. Imported only on IO
// platforms via db_recovery.dart — never compiled into web builds.
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_paths.dart';
import 'test_env.dart';

// One documents-folder lookup per process (see app_paths.dart).
export '../app_paths.dart' show appDocumentsDir;

/// Database file name. Kept in one place so quarantine and connection agree.
const kDbFileName = 'dhadda.sqlite';

/// One-time safety copy taken before the Round 3 schema migration. The file
/// stays in the same app-private directory; a failed copy never blocks startup
/// (the migration itself is guarded and resumable).
Future<String> backupDatabaseBeforeMigration() async {
  try {
    final dir = await appDocumentsDir();
    final source = File(p.join(dir.path, kDbFileName));
    final target = p.join(dir.path, 'dhadda.pre-round3.sqlite');
    // Synchronous stat calls: microseconds, where each async exists() costs
    // ~15-20 ms of a cold start on the Redmi (the database waits on these).
    if (!source.existsSync() || File(target).existsSync()) return '';
    await source.copy(target);
    return target;
  } catch (_) {
    return '';
  }
}

/// Moves an unreadable database file aside so the app can start clean without
/// destroying whatever the file still contains, and returns the new file name
/// (or an empty string when there was nothing to move).
///
/// Never throws: a recovery path that itself fails must not take the app down
/// with it, and the caller falls back to the prefs backend either way.
/// One-time safety copy taken before the ledger (v4) schema migration. The
/// Round 3 copy is deliberately left alone: an install that already has it
/// still needs a fresh pre-ledger file. Best effort, never blocks startup.
Future<String> backupDatabaseBeforeLedgerMigration() async {
  try {
    final dir = await appDocumentsDir();
    final source = File(p.join(dir.path, kDbFileName));
    final target = p.join(dir.path, 'dhadda.pre-ledger.sqlite');
    // Synchronous stat calls, as above.
    if (!source.existsSync() || File(target).existsSync()) return '';
    await source.copy(target);
    return target;
  } catch (_) {
    return '';
  }
}

Future<String> quarantineDatabaseFile() async {
  try {
    final dir = await appDocumentsDir();
    final source = File(p.join(dir.path, kDbFileName));
    if (!await source.exists()) return '';
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[^0-9]'),
      '',
    );
    final target = 'dhadda.corrupt-$stamp.sqlite';
    await source.rename(p.join(dir.path, target));
    return target;
  } catch (_) {
    return '';
  }
}

/// Test-only: the folders [deleteOwnerFiles] works in. Without it a test
/// deletes nothing, so it cannot reach the computer's own folders.
@visibleForTesting
({String docs, String? cache})? debugOwnerDirs;

// Safety copies, files set aside as unreadable, profile pictures.
final _ownedDocs = RegExp(
  r'^(dhadda\.(pre-round3|pre-ledger|corrupt-\d+)\.sqlite|avatar_\d+\.png)$',
);

const _uuid = r'[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}';

// What the share sheet and the pickers leave in the cache: exports, imported
// backups and copies of pictures.
final _uuidDir = RegExp('^$_uuid\$');
final _pickedFile = RegExp(
  '^(scaled_.+|$_uuid\\d*)\\.(jpe?g|png|webp|mp4)\$',
  caseSensitive: false,
);

/// Deletes the files outside the database that hold the owner's data, for
/// Erase all. Only names the app and its plugins write; each on its own, so
/// one that will not go does not keep the rest.
Future<void> deleteOwnerFiles() async {
  var dirs = debugOwnerDirs;
  if (dirs == null) {
    if (isFlutterTest) return;
    try {
      dirs = (
        docs: (await appDocumentsDir()).path,
        // Elsewhere the temporary folder is shared with other programs.
        cache: Platform.isAndroid
            ? (await getTemporaryDirectory()).path
            : null,
      );
    } catch (_) {
      return;
    }
  }
  await _delete(dirs.docs, _ownedDocs.hasMatch);
  final cache = dirs.cache;
  if (cache == null) return;
  await _delete(cache, _pickedFile.hasMatch);
  await _delete(p.join(cache, 'share_plus'), (_) => true);
  await _delete(p.join(cache, kBackupCacheFolder), (_) => true);
  await _delete(p.join(cache, 'file_picker'), (_) => true, deep: true);
  try {
    await for (final e in Directory(cache).list(followLinks: false)) {
      if (e is Directory && _uuidDir.hasMatch(p.basename(e.path))) {
        await _delete(e.path, (_) => true);
      }
    }
  } catch (_) {}
}

/// The files of [folder] whose name is [owned]; folders stay.
Future<void> _delete(
  String folder,
  bool Function(String name) owned, {
  bool deep = false,
}) async {
  try {
    final found = await Directory(
      folder,
    ).list(recursive: deep, followLinks: false).toList();
    for (final file in found.whereType<File>()) {
      if (!owned(p.basename(file.path))) continue;
      try {
        await file.delete();
      } catch (_) {}
    }
  } catch (_) {
    // Never written, so there is no folder.
  }
}
