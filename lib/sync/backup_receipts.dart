// Receipt photos inside a backup file the user exports. They travel as one
// extra `receipts` list in the same JSON, so a version of the app that does
// not know it still reads the rest. Sync payloads and the rolling local
// backups never carry photos.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute;

import '../receipts.dart';

const _key = 'receipts';

/// [json] with the photos of [entryIds] added. Throws when a photo cannot be
/// read: a backup must not leave one out without saying so.
Future<String> addReceiptsToBackup(
  String json,
  Set<String> entryIds, {
  ReceiptStore? store,
}) async {
  final receipts = store ?? await ReceiptStore.create();
  final files = await receipts.filesFor(entryIds);
  if (files.isEmpty) return json;
  return compute(_addReceipts, (json: json, files: files));
}

String _addReceipts(({String json, List<ReceiptFile> files}) input) {
  final out = StringBuffer();
  _writeParts(input.json, input.files, out.write);
  return out.toString();
}

/// The same backup written straight to the file at [path], one photo at a
/// time: auto backup runs as the app is left, when memory is short.
Future<void> writeBackupFile(
  String path,
  String json,
  List<ReceiptFile> files,
) => compute(_writeFile, (path: path, json: json, files: files));

void _writeFile(({String path, String json, List<ReceiptFile> files}) input) {
  final out = File(input.path).openSync(mode: FileMode.write);
  try {
    _writeParts(input.json, input.files, out.writeStringSync);
    out.flushSync();
  } finally {
    out.closeSync();
  }
}

void _writeParts(
  String json,
  List<ReceiptFile> files,
  void Function(String) write,
) {
  if (files.isEmpty) return write(json);
  write(json.substring(0, json.lastIndexOf('}')));
  write(',"$_key":[');
  for (final (i, file) in files.indexed) {
    if (i > 0) write(',');
    write(
      jsonEncode({
        'entryId': file.entryId,
        'name': file.name,
        'data': base64Encode(File(file.path).readAsBytesSync()),
      }),
    );
  }
  write(']}');
}

/// A backup file taken apart: the entries as any version wrote them, and the
/// photos that came with them.
typedef BackupParts = ({String json, List<BackupReceipt> receipts});

Future<BackupParts> splitBackup(String raw) => compute(_split, raw);

BackupParts _split(String raw) {
  final whole = (json: raw, receipts: const <BackupReceipt>[]);
  if (!raw.contains('"$_key"')) return whole;
  try {
    final map = jsonDecode(raw);
    if (map is! Map<String, dynamic>) return whole;
    final rows = map.remove(_key);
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
    );
  } catch (_) {
    return whole; // The import itself says that it cannot be read.
  }
}
