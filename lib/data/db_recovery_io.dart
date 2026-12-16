// Native (Android/desktop) database file recovery. Imported only on IO
// platforms via db_recovery.dart — never compiled into web builds.
import 'dart:io';

import 'package:path/path.dart' as p;

import '../app_paths.dart';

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