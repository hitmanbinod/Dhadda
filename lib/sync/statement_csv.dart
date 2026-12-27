import 'dart:convert';
import 'dart:typed_data';

/// Reads delimited text (RFC 4180). Pure Dart.

/// The text of a file: UTF-8 or UTF-16 by its mark, else latin1 when it is
/// not valid UTF-8.
String decodeText(Uint8List bytes) {
  if (bytes.length >= 2) {
    final le = bytes[0] == 0xFF && bytes[1] == 0xFE;
    if (le || (bytes[0] == 0xFE && bytes[1] == 0xFF)) {
      final d = ByteData.sublistView(bytes);
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          d.getUint16(i, le ? Endian.little : Endian.big),
      ]);
    }
  }
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  final body = Uint8List.sublistView(bytes, start);
  try {
    return utf8.decode(body);
  } on FormatException {
    return latin1.decode(body);
  }
}

/// Rows of fields. A quoted field may hold the separator, doubled quotes and
/// line breaks. Blank lines are dropped. At most [maxRows] are read.
List<List<String>> parseCsv(
  String text,
  String separator, {
  int maxRows = 100000,
}) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var wasQuoted = false;
  final sep = separator.codeUnitAt(0);
  const quote = 0x22, cr = 0x0D, lf = 0x0A;

  void endField() {
    row.add(field.toString());
    field.clear();
    wasQuoted = false;
  }

  void endRow() {
    endField();
    if (row.length > 1 || row.first.trim().isNotEmpty) rows.add(row);
    row = <String>[];
  }

  // Where the plain text not yet copied starts.
  var from = 0;
  void take(int to) {
    if (to > from) field.write(text.substring(from, to));
  }

  for (var i = 0; i < text.length && rows.length < maxRows; i++) {
    final c = text.codeUnitAt(i);
    if (quoted) {
      if (c != quote) continue;
      take(i);
      if (i + 1 < text.length && text.codeUnitAt(i + 1) == quote) {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
      from = i + 1;
    } else if (c == quote && !wasQuoted && i == from && field.isEmpty) {
      quoted = wasQuoted = true;
      from = i + 1;
    } else if (c == sep) {
      take(i);
      endField();
      from = i + 1;
    } else if (c == cr || c == lf) {
      take(i);
      endRow();
      if (c == cr && i + 1 < text.length && text.codeUnitAt(i + 1) == lf) i++;
      from = i + 1;
    }
  }
  if (rows.length < maxRows) {
    take(text.length);
    if (field.isNotEmpty || row.isNotEmpty || wasQuoted) endRow();
  }
  return rows;
}
