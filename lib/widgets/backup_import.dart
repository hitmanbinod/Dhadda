import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../app_dates.dart';
import '../qr_cards.dart';
import '../receipts.dart';
import '../store.dart';
import '../sync/backup_crypto.dart';
import '../sync/backup_receipts.dart';
import '../sync/file_sync.dart';
import '../theme/app_icons.dart';
import 'app_snack_bar.dart';
import 'avatar_photo_stub.dart'
    if (dart.library.io) 'avatar_photo_io.dart';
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
  BackupParts? parts;
  var written = const <String>[];
  if (pick >= 0) {
    final copy = copies[pick];
    restored = await store.restoreAfterDatabaseProblem(
      file: copy.file,
      json: copy.json,
    );
  } else {
    final payload = await _pickBackup(context);
    if (payload == null) return;
    parts = await splitBackup(payload);
    written = await _writeQrPictures(parts);
    restored = await store.restoreAfterDatabaseProblem(json: parts.json);
  }
  await QrCardStore.removeUnused(written, store.qrCards);
  if (!restored) {
    AppSnackBar.showOn(
      messenger,
      'Could not restore that backup. Try another one.',
    );
    return;
  }
  final pictures = parts == null ? null : await _restorePictures(store, parts);
  AppSnackBar.showOn(
    messenger,
    pictures?.whole ?? true
        ? 'Backup restored.'
        : 'Backup restored. $_picturesMissing',
  );
}

const _picturesMissing = 'Some pictures could not be saved.';

/// Before the import, so a card never shows without its picture. What did not
/// fit is missed by [_restorePictures].
Future<List<String>> _writeQrPictures(BackupParts parts) async {
  if (parts.qrPictures.isEmpty) return const [];
  return (await QrCardStore.create()).restore(parts.qrPictures);
}

/// Receipts and the profile photo of an import that is in [store]. [whole] is
/// false when a picture of the file, a QR card's too, could not be written.
Future<({int receipts, bool whole})> _restorePictures(
  ExpenseStore store,
  BackupParts parts,
) async {
  var receipts = 0;
  var whole = true;
  final named = {for (final f in parts.qrPictures) f.name};
  for (final card in store.qrCards) {
    final name = p.basename(card.imagePath);
    if (named.contains(name) && !File(card.imagePath).existsSync()) {
      whole = false;
    }
  }
  try {
    receipts = parts.receipts.isEmpty
        ? 0
        : await (await ReceiptStore.create()).restore(parts.receipts, {
            for (final t in store.transactions) t.id,
          });
  } catch (_) {
    whole = false;
  }
  final photo = parts.profilePhoto;
  // Only for the profile that came with it, and only when it is not here.
  if (photo != null &&
      store.avatarPhotoPath.split('/').last == photo.name &&
      !File(store.avatarPhotoPath).existsSync()) {
    try {
      final path = await saveAvatarPng(base64Decode(photo.data));
      if (path.isNotEmpty) store.adoptProfilePhoto(path);
    } catch (_) {
      whole = false;
    }
  }
  return (receipts: receipts, whole: whole);
}

/// Merges a readable backup into [store], then its photos, and returns what
/// to say about it.
Future<String> importBackupPayload(ExpenseStore store, String payload) async {
  final parts = await splitBackup(payload);
  final written = await _writeQrPictures(parts);
  final msg = await store.importFilePayload(parts.json);
  await QrCardStore.removeUnused(written, store.qrCards);
  store.noteSynced();
  final (receipts: added, :whole) = await _restorePictures(store, parts);
  if (!whole) return '$msg $_picturesMissing';
  if (added == 0) return msg;
  final photos = '$added receipt${added == 1 ? '' : 's'}';
  return msg == ExpenseStore.nothingNewToImport
      ? 'Imported $photos from the file.'
      : '$msg $photos added.';
}
