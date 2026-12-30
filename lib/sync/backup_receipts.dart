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
  final end = input.json.lastIndexOf('}');
  final out = StringBuffer(input.json.substring(0, end))..write(',"$_key":[');
  for (final (i, file) in input.files.indexed) {
    if (i > 0) out.write(',');
    out.write(
      jsonEncode({
        'entryId': file.entryId,
        'name': file.name,
        'data': base64Encode(File(file.path).readAsBytesSync()),
      }),
    );
  }
  out.write(']}');
  return out.toString();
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
