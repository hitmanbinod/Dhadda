import 'package:flutter/material.dart';

import '../store.dart';
import '../sync/backup_crypto.dart';
import '../sync/file_sync.dart';
import 'app_snack_bar.dart';
import 'backup_password.dart';

/// The one backup import: pick a file, ask for the passphrase if it is
/// encrypted, merge it into the store and say what happened.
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
  if (BackupCrypto.isEncrypted(raw)) {
    final pw = await askBackupPassword(context, confirm: false);
    if (pw == null || !context.mounted) return false;
    try {
      payload = await BackupCrypto.decrypt(raw, pw);
    } catch (e) {
      say(e is FormatException ? e.message : 'Could not decrypt.');
      return false; // wrong password (told)
    }
  }

  final msg = await store.importFilePayload(payload);
  store.noteSynced();
  say(msg);
  return true;
}
