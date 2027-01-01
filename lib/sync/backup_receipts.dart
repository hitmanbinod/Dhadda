// The pictures inside a backup file the user exports: receipt photos, the
// pictures of QR cards and the profile photo. They travel as extra `receipts`,
// `qrPictures` and `profilePhoto` keys in the same JSON, so a version of the
// app that does not know one still reads the rest. Sync payloads and the
// rolling local backups never carry pictures.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:path/path.dart' as p;

import '../qr_cards.dart';
import '../receipts.dart';
import '../store.dart';
import 'backup_crypto.dart';

const _key = 'receipts';
const _qrKey = 'qrPictures';
const _profileKey = 'profilePhoto';

/// The picture files a backup takes along. [profile] is null without a photo.
typedef BackupPictures = ({
  List<ReceiptFile> receipts,
  List<QrFile> qr,
  QrFile? profile,
});

final _profileName = RegExp(r'^avatar_\d+\.png$');

/// Everything of [store] that a backup holds as a file.
Future<BackupPictures> backupPicturesOf(ExpenseStore store) async {
  final photo = store.avatarPhotoPath;
  return (
    receipts: store.backupReceipts
        ? await (await ReceiptStore.create()).filesFor({
            for (final t in store.transactions) t.id,
          })
        : const <ReceiptFile>[],
    qr: QrCardStore.filesOf(store.qrCards),
    profile: _profileName.hasMatch(p.basename(photo)) && File(photo).existsSync()
        ? (name: p.basename(photo), path: photo)
        : null,
  );
}

/// What an export holds: everything recorded, with its pictures. Throws when
/// one cannot be read: a backup must not leave it out without saying so.
Future<String> backupText(ExpenseStore store) async {
  final json = store.exportJson();
  return compute(_addPictures, (
    json: json,
    files: await backupPicturesOf(store),
  ));
}

String _addPictures(({String json, BackupPictures files}) input) {
  final out = StringBuffer();
  _writeParts(input.json, input.files, out.write);
  return out.toString();
}

/// The same backup written straight to the file at [path], one picture at a
/// time: auto backup runs as the app is left, when memory is short. With a
/// [key] the file is encrypted, and nothing readable touches the disk.
Future<void> writeBackupFile(
  String path,
  String json,
  BackupPictures files, {
  BackupKey? key,
}) => compute(_writeFile, (path: path, json: json, files: files, key: key));

Future<void> _writeFile(
  ({String path, String json, BackupPictures files, BackupKey? key}) input,
) async {
  final key = input.key;
  final clear = BytesBuilder(copy: false);
  if (key != null) {
    _writeParts(input.json, input.files, (s) => clear.add(utf8.encode(s)));
  }
  final out = File(input.path).openSync(mode: FileMode.write);
  try {
    if (key == null) {
      _writeParts(input.json, input.files, out.writeStringSync);
    } else {
      await BackupCrypto.encryptTo(clear.takeBytes(), key, out.writeStringSync);
    }
    out.flushSync();
  } finally {
    out.closeSync();
  }
}

void _writeParts(
  String json,
  BackupPictures files,
  void Function(String) write,
) {
  final (:receipts, :qr, :profile) = files;
  if (receipts.isEmpty && qr.isEmpty && profile == null) return write(json);
  String data(String path) => base64Encode(File(path).readAsBytesSync());
  write(json.substring(0, json.lastIndexOf('}')));
  for (final (i, f) in receipts.indexed) {
    write(i == 0 ? ',"$_key":[' : ',');
    write(
      jsonEncode({'entryId': f.entryId, 'name': f.name, 'data': data(f.path)}),
    );
  }
  if (receipts.isNotEmpty) write(']');
  for (final (i, f) in qr.indexed) {
    write(i == 0 ? ',"$_qrKey":[' : ',');
    write(jsonEncode({'name': f.name, 'data': data(f.path)}));
  }
  if (qr.isNotEmpty) write(']');
  if (profile != null) {
    write(',"$_profileKey":');
    write(jsonEncode({'name': profile.name, 'data': data(profile.path)}));
  }
  write('}');
}

/// A backup file taken apart: the entries as any version wrote them, and the
/// pictures that came with them.
typedef BackupParts = ({
  String json,
  List<BackupReceipt> receipts,
  List<BackupQrPicture> qrPictures,
  BackupQrPicture? profilePhoto,
});

Future<BackupParts> splitBackup(String raw) => compute(_split, raw);

BackupParts _split(String raw) {
  final whole = (
    json: raw,
    receipts: const <BackupReceipt>[],
    qrPictures: const <BackupQrPicture>[],
    profilePhoto: null,
  );
  if (![_key, _qrKey, _profileKey].any((k) => raw.contains('"$k"'))) {
    return whole;
  }
  try {
    final map = jsonDecode(raw);
    if (map is! Map<String, dynamic>) return whole;
    final rows = map.remove(_key);
    final qrRows = map.remove(_qrKey);
    final profile = map.remove(_profileKey);
    return (
      json: jsonEncode(map),
      receipts: [
        if (rows is List)
          for (final row in rows)
            if (row case {
              'entryId': final String entryId,
              'name': final String name,
              'data': final String data,
            })
              (entryId: entryId, name: name, data: data),
      ],
      qrPictures: [
        if (qrRows is List)
          for (final row in qrRows)
            if (row case {'name': final String name, 'data': final String data})
              (name: name, data: data),
      ],
      profilePhoto: switch (profile) {
        {'name': final String name, 'data': final String data}
            when _profileName.hasMatch(name) =>
          (name: name, data: data),
        _ => null,
      },
    );
  } catch (_) {
    return whole; // The import itself says that it cannot be read.
  }
}
