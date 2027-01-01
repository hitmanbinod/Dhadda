import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../receipts.dart';
import '../store.dart';
import '../sync/backup_crypto.dart';
import '../sync/backup_receipts.dart';
import '../sync/file_sync.dart';
import '../theme/app_icons.dart';
import 'app_snack_bar.dart';
import 'backup_password.dart';
import 'form/picker_sheet.dart';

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
  final payload = await _pickBackup(context);
  if (payload == null) return false;
  AppSnackBar.showOn(messenger, await importBackupPayload(store, payload));
  return true;
}

/// The readable text of a backup file the owner picks. Null when cancelled or
/// when the password was wrong (told).
Future<String?> _pickBackup(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final raw = await FileSync.importJson();
  if (raw == null || !context.mounted) return null;
  final encrypted = await compute(BackupCrypto.isEncrypted, raw);
  if (!encrypted) return raw;
  if (!context.mounted) return null;
  final pw = await askBackupPassword(context, confirm: false);
  if (pw == null) return null;
  try {
    return await compute(_decrypt, (raw, pw));
  } catch (e) {
    AppSnackBar.showOn(
      messenger,
      e is FormatException ? e.message : 'Could not decrypt.',
    );
    return null;
  }
}

/// "Restore a backup" on the page for a database that will not open: a copy
/// this phone kept by itself, or a backup file. The list opens only when
/// there is such a copy.
Future<void> restoreUnreadableDatabase(
  BuildContext context,
  ExpenseStore store,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final copies = await store.keptCopies();
  if (!context.mounted) return;
  var pick = -1;
  if (copies.isNotEmpty) {
    final picked = await showPickerSheet<int>(
      context,
      title: 'Restore a backup',
      selected: null,
      items: [
        for (final (i, copy) in copies.indexed)
          PickerItem(
            value: i,
            label:
                '${appDayStr(copy.when)} · before an '
                '${copy.file.isEmpty ? 'import' : 'update'}',
            icon: AppIcons.archive,
          ),
      ],
      newLabel: 'Choose a file',
      onCreateNew: () async => -1,
    );
    if (picked == null || !context.mounted) return;
    pick = picked;
  }
  final bool restored;
  var receipts = const <BackupReceipt>[];
  if (pick >= 0) {
    final copy = copies[pick];
    restored = await store.restoreAfterDatabaseProblem(
      file: copy.file,
      json: copy.json,
    );
  } else {
    final payload = await _pickBackup(context);
    if (payload == null) return;
    final parts = await splitBackup(payload);
    receipts = parts.receipts;
    restored = await store.restoreAfterDatabaseProblem(json: parts.json);
  }
  if (!restored) {
    AppSnackBar.showOn(
      messenger,
      'Could not restore that backup. Try another one.',
    );
    return;
  }
  var message = 'Backup restored.';
  if (receipts.isNotEmpty) {
    try {
      await (await ReceiptStore.create()).restore(receipts, {
        for (final t in store.transactions) t.id,
      });
    } catch (_) {
      message = 'Backup restored. Some receipts could not be saved.';
    }
  }
  AppSnackBar.showOn(messenger, message);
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
