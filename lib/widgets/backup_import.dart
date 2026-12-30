import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../receipts.dart';
import '../store.dart';
import '../sync/backup_crypto.dart';
import '../sync/backup_receipts.dart';
import '../sync/file_sync.dart';
import 'app_snack_bar.dart';
import 'backup_password.dart';

Future<String> _decrypt((String, String) input) =>
    BackupCrypto.decrypt(input.$1, input.$2);

/// The one backup import: pick a file, ask for the passphrase if it is
/// encrypted, merge it into the store, put its receipt photos back and say
/// what happened.
///
/// Used by Settings' Backup & Import and by Welcome's "Restore a backup".
/// Returns true when a file was picked and imported (the store may or may not
/// have gained entries; check the store for that).
Future<bool> importBackupFile(BuildContext context, ExpenseStore store) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String msg) => AppSnackBar.showOn(messenger, msg);

  final raw = await FileSync.importJson();
  if (raw == null) return false; // cancelled
  if (!context.mounted) return false;

  var payload = raw;
  final encrypted = await compute(BackupCrypto.isEncrypted, raw);
  if (!context.mounted) return false;
  if (encrypted) {
    final pw = await askBackupPassword(context, confirm: false);
    if (pw == null || !context.mounted) return false;
    try {
      payload = await compute(_decrypt, (raw, pw));
    } catch (e) {
      say(e is FormatException ? e.message : 'Could not decrypt.');
      return false; // wrong password (told)
    }
  }

  say(await importBackupPayload(store, payload));
  return true;
}

/// Merges a readable backup into [store], then its photos, and returns what
/// to say about it.
Future<String> importBackupPayload(ExpenseStore store, String payload) async {
  final parts = await splitBackup(payload);
  final msg = await store.importFilePayload(parts.json);
  store.noteSynced();
  if (parts.receipts.isEmpty) return msg;
  final int added;
  try {
    added = await (await ReceiptStore.create()).restore(parts.receipts, {
      for (final t in store.transactions) t.id,
    });
  } catch (_) {
    return '$msg Some receipts could not be saved.';
  }
  if (added == 0) return msg;
  final photos = '$added receipt${added == 1 ? '' : 's'}';
  return msg == ExpenseStore.nothingNewToImport
      ? 'Imported $photos from the file.'
      : '$msg $photos added.';
}
