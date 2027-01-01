// Native (Android/desktop) database file recovery. Imported only on IO
// platforms via db_recovery.dart — never compiled into web builds.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_paths.dart';
import 'test_env.dart';

// One documents-folder lookup per process (see app_paths.dart).
export '../app_paths.dart' show appDocumentsDir;

/// Database file name. Kept in one place so quarantine and connection agree.
const kDbFileName = 'dhadda.sqlite';

/// SQLite keeps a change that was cut short next to the database. Without it a
/// copy of the database can be unreadable, so these always go along.
const _sidecars = ['-journal', '-wal', '-shm'];

/// Copies made before an upgrade that are kept, the newest first.
const _keptCopies = 2;

final _copyName = RegExp(r'^dhadda\.pre-v(\d+)\.sqlite$');
final _asideName = RegExp(r'^dhadda\.corrupt-\d+\.sqlite$');

/// The schema version in the file's own header (bytes 60 to 63), or 0 when it
/// is not an SQLite database. Microseconds: the database waits on this.
int _schemaOf(File file) {
  final open = file.openSync();
  try {
    final head = open.readSync(100);
    if (head.length < 100 ||
        String.fromCharCodes(head, 0, 15) != 'SQLite format 3') {
      return 0;
    }
    return ByteData.sublistView(head).getUint32(60);
  } finally {
    open.closeSync();
  }
}

/// Copies [from] with what SQLite keeps beside it. The database itself comes
/// last, under its name only once whole, so a copy is never half made.
Future<void> _copyDatabase(File from, String to) async {
  for (final end in _sidecars) {
    final side = File('${from.path}$end');
    if (side.existsSync()) await side.copy('$to$end');
  }
  final part = await from.copy('$to.part');
  await part.rename(to);
}

Future<void> _deleteDatabase(String path) async {
  for (final end in ['', ..._sidecars]) {
    final file = File('$path$end');
    if (file.existsSync()) await file.delete();
  }
}

/// Copies the database before an upgrade to schema [to] changes it, and
/// returns the copy's path ('' when there is nothing to upgrade). A copy that
/// exists is kept: an upgrade that was cut short has changed the file since.
/// Best effort: a full phone must not keep the app from opening.
Future<String> backupDatabaseBeforeUpgrade(int to) async {
  try {
    final dir = await appDocumentsDir();
    final source = File(p.join(dir.path, kDbFileName));
    if (!source.existsSync()) return '';
    final from = _schemaOf(source);
    if (from <= 0 || from >= to) return '';
    final target = p.join(dir.path, 'dhadda.pre-v$to.sqlite');
    if (File(target).existsSync()) return '';
    await _copyDatabase(source, target);
    final older = [
      for (final f in dir.listSync().whereType<File>())
        ?_copyName.firstMatch(p.basename(f.path)),
    ]..sort((a, b) => int.parse(b[1]!).compareTo(int.parse(a[1]!)));
    for (final old in older.skip(_keptCopies)) {
      await _deleteDatabase(p.join(dir.path, old[0]!));
    }
    return target;
  } catch (_) {
    return '';
  }
}

/// The copies made before upgrades, the newest first.
Future<List<({String name, DateTime when})>> databaseCopies() async {
  try {
    final dir = await appDocumentsDir();
    return [
      for (final f in dir.listSync().whereType<File>())
        if (_copyName.hasMatch(p.basename(f.path)) && _schemaOf(f) > 0)
          (name: p.basename(f.path), when: f.lastModifiedSync()),
    ]..sort((a, b) => b.when.compareTo(a.when));
  } catch (_) {
    return const [];
  }
}

/// Puts a copy of [name] in the database's place, which must be empty.
Future<bool> useDatabaseCopy(String name) async {
  if (!_copyName.hasMatch(name)) return false;
  try {
    final dir = await appDocumentsDir();
    final target = p.join(dir.path, kDbFileName);
    if (File(target).existsSync()) return false;
    await _copyDatabase(File(p.join(dir.path, name)), target);
    return true;
  } catch (_) {
    return false;
  }
}

/// Moves an unreadable database file aside so the app can start clean without
/// destroying whatever the file still contains, and returns the new file name
/// (or an empty string when there was nothing to move).
///
/// Never throws: a recovery path that itself fails must not take the app down
/// with it, and the caller falls back to the prefs backend either way.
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
    await _moveDatabase(source.path, p.join(dir.path, target));
    return target;
  } catch (_) {
    return '';
  }
}

Future<void> _moveDatabase(String from, String to) async {
  await File(from).rename(to);
  for (final end in _sidecars) {
    final side = File('$from$end');
    if (side.existsSync()) await side.rename('$to$end');
  }
}

/// Undoes [quarantineDatabaseFile]: what was made in its place goes.
Future<void> putDatabaseBack(String name) async {
  if (!_asideName.hasMatch(name)) return;
  try {
    final dir = await appDocumentsDir();
    final aside = p.join(dir.path, name);
    if (!File(aside).existsSync()) return;
    final target = p.join(dir.path, kDbFileName);
    await _deleteDatabase(target);
    await _moveDatabase(aside, target);
  } catch (_) {
    // It stays aside, under its own name.
  }
}

/// Whether an unreadable database was set aside on this phone. Its entries
/// may still come back, so their receipts are not leftovers.
Future<bool> hasDatabaseAside() async {
  try {
    final dir = await appDocumentsDir();
    return dir.listSync().any((f) => _asideName.hasMatch(p.basename(f.path)));
  } catch (_) {
    return false;
  }
}

/// Test-only: the folders [deleteOwnerFiles] works in. Without it a test
/// deletes nothing, so it cannot reach the computer's own folders.
@visibleForTesting
({String docs, String? cache})? debugOwnerDirs;

// Safety copies, files set aside as unreadable, profile pictures.
final _ownedDocs = RegExp(
  r'^(dhadda\.(pre-round3|pre-ledger|pre-v\d+|corrupt-\d+)\.sqlite'
  r'(-journal|-wal|-shm|\.part)?|avatar_\d+\.png)$',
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
