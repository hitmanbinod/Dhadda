import 'dart:math';
import 'dart:typed_data';

/// Reads the first sheet of an old Excel file (BIFF8 .xls), from Microsoft's
/// published [MS-CFB] and [MS-XLS] formats. Pure Dart.

/// The one thing [readXlsSheet] throws: not a file it can read, or a damaged
/// one.
class XlsDamaged implements Exception {
  const XlsDamaged();

  @override
  String toString() => 'XlsDamaged';
}

/// Whether [bytes] start like a compound file, which .xls is.
bool looksLikeXls(Uint8List bytes) =>
    bytes.length >= 8 &&
    bytes[0] == 0xD0 &&
    bytes[1] == 0xCF &&
    bytes[2] == 0x11 &&
    bytes[3] == 0xE0 &&
    bytes[4] == 0xA1 &&
    bytes[5] == 0xB1 &&
    bytes[6] == 0x1A &&
    bytes[7] == 0xE1;

/// Far more than any statement holds.
const _maxRows = 100000;
const _maxCells = 1500000;

Never _damaged() => throw const XlsDamaged();

/// The first sheet, row by row: column number to text.
List<Map<int, String>> readXlsSheet(Uint8List bytes) {
  try {
    return _sheet(_workbook(bytes));
  } on XlsDamaged {
    rethrow;
  } catch (_) {
    // Whatever a damaged file trips over (a range, a number too large).
    _damaged();
  }
}

/// The "Workbook" stream of the compound file.
Uint8List _workbook(Uint8List b) {
  if (!looksLikeXls(b) || b.length < 1536) _damaged();
  final d = ByteData.sublistView(b);
  int u32(int o) => d.getUint32(o, Endian.little);
  final shift = d.getUint16(30, Endian.little);
  if (shift != 9 && shift != 12) _damaged();
  final size = 1 << shift;
  // No chain or table can name more sectors than the file holds.
  final sectors = b.length ~/ size;
  int at(int s) => (s + 1) * size;
  const end = 0xFFFFFFFA; // anything from here up is a marker, not a sector

  final fatSectors = <int>[
    for (var i = 0; i < 109; i++)
      if (u32(76 + i * 4) < end) u32(76 + i * 4),
  ];
  var more = u32(68);
  for (var guard = 0; more < end; guard++) {
    if (guard > sectors) _damaged();
    for (var i = 0; i < size ~/ 4 - 1; i++) {
      final s = u32(at(more) + i * 4);
      if (s < end) fatSectors.add(s);
    }
    if (fatSectors.length > sectors) _damaged();
    more = u32(at(more) + size - 4);
  }
  final fat = <int>[
    for (final s in fatSectors)
      for (var i = 0; i < size ~/ 4; i++) u32(at(s) + i * 4),
  ];

  Uint8List chain(int start) {
    final out = BytesBuilder(copy: false);
    var n = 0;
    for (var s = start; s < end; s = fat[s]) {
      // A chain that loops never ends by itself.
      if (s >= fat.length || n++ > sectors) _damaged();
      out.add(Uint8List.sublistView(b, at(s), min(at(s) + size, b.length)));
    }
    return out.toBytes();
  }

  final dir = chain(u32(48));
  final dd = ByteData.sublistView(dir);
  int? rootStart, start, length;
  for (var e = 0; e + 128 <= dir.length; e += 128) {
    final nameLength = dd.getUint16(e + 64, Endian.little);
    if (nameLength < 2 || nameLength > 64) continue;
    final name = String.fromCharCodes([
      for (var i = 0; i < nameLength - 2; i += 2)
        dd.getUint16(e + i, Endian.little),
    ]);
    if (dir[e + 66] == 5) rootStart = dd.getUint32(e + 116, Endian.little);
    if (name == 'Workbook') {
      start = dd.getUint32(e + 116, Endian.little);
      length = dd.getUint32(e + 120, Endian.little);
    }
  }
  if (start == null || length == null || rootStart == null) _damaged();
  if (length > b.length) _damaged();

  final Uint8List whole;
  if (length >= u32(56)) {
    whole = chain(start);
  } else {
    // A small stream lives in 64 byte pieces inside the root's own stream.
    final mini = chain(rootStart);
    final table = ByteData.sublistView(chain(u32(60)));
    final out = BytesBuilder();
    var n = 0;
    for (var s = start; s < end; s = table.getUint32(s * 4, Endian.little)) {
      if (n++ > table.lengthInBytes ~/ 4) _damaged();
      out.add(Uint8List.sublistView(mini, s * 64, s * 64 + 64));
    }
    whole = out.toBytes();
  }
  if (whole.length < length) _damaged();
  return Uint8List.sublistView(whole, 0, length);
}

/// The shared texts, which Excel cuts into records of 8 KB.
List<String> _sharedTexts(List<Uint8List> parts) {
  var p = 0, i = 0;
  var total = 0;
  for (final part in parts) {
    total += part.length;
  }
  int byte() {
    while (i >= parts[p].length) {
      p++;
      i = 0;
    }
    return parts[p][i++];
  }

  int u16() => byte() | byte() << 8;
  int u32() => u16() | u16() << 16;
  u32();
  final count = u32();
  // Each text takes at least three bytes.
  if (count > total ~/ 3) _damaged();
  final out = <String>[];
  for (var k = 0; k < count; k++) {
    final n = u16();
    var flags = byte();
    final runs = flags & 8 != 0 ? u16() : 0;
    final extra = flags & 4 != 0 ? u32() : 0;
    final units = Uint16List(n);
    for (var c = 0; c < n; c++) {
      // Text that runs into the next record starts again with its width.
      if (i >= parts[p].length) {
        p++;
        i = 0;
        flags = byte();
      }
      units[c] = flags & 1 != 0 ? u16() : byte();
    }
    final skip = runs * 4 + extra;
    if (skip > total) _damaged();
    for (var c = 0; c < skip; c++) {
      byte();
    }
    out.add(String.fromCharCodes(units));
  }
  return out;
}

/// A text written in the record itself: length, width, characters.
String _text(ByteData d, int o, int end) {
  final n = d.getUint16(o, Endian.little);
  final wide = d.getUint8(o + 2) & 1 != 0;
  if (o + 3 + n * (wide ? 2 : 1) > end) _damaged();
  return String.fromCharCodes([
    for (var c = 0; c < n; c++)
      wide ? d.getUint16(o + 3 + c * 2, Endian.little) : d.getUint8(o + 3 + c),
  ]);
}

String _number(double v) =>
    v.isFinite && v.abs() < 1e15 && v == v.roundToDouble()
    ? v.toStringAsFixed(0)
    : '$v';

/// Excel's short form of a number.
double _rk(int v) {
  final double n;
  if (v & 2 != 0) {
    n = (v.toSigned(32) >> 2).toDouble();
  } else {
    n = (ByteData(8)..setUint32(4, v & 0xFFFFFFFC, Endian.little)).getFloat64(
      0,
      Endian.little,
    );
  }
  return v & 1 != 0 ? n / 100 : n;
}

List<Map<int, String>> _sheet(Uint8List w) {
  final d = ByteData.sublistView(w);
  final shared = <Uint8List>[];
  List<String>? texts;
  final rows = <int, Map<int, String>>{};
  var cells = 0;
  var last = 0, ends = 0;
  // A formula whose text result is in the record that follows.
  ({int row, int col})? waiting;

  void put(int row, int col, String value) {
    if (++cells > _maxCells) _damaged();
    (rows[row] ??= {})[col] = value;
    if (rows.length > _maxRows) _damaged();
  }

  // The first end closes the workbook's own part, the second the first sheet.
  for (var p = 0; ends < 2 && p + 4 <= w.length;) {
    final kind = d.getUint16(p, Endian.little);
    final length = d.getUint16(p + 2, Endian.little);
    final o = p + 4;
    if (o + length > w.length) _damaged();
    int row() => d.getUint16(o, Endian.little);
    int col() => d.getUint16(o + 2, Endian.little);

    switch (kind) {
      case 0x2F: // password protected
        _damaged();
      case 0xFC: // shared texts
        shared.add(Uint8List.sublistView(w, o, o + length));
      case 0x3C when last == 0xFC:
        shared.add(Uint8List.sublistView(w, o, o + length));
      case 0xFD: // a cell naming a shared text
        texts ??= _sharedTexts(shared);
        put(row(), col(), texts[d.getUint32(o + 6, Endian.little)]);
      case 0x204: // a cell holding its text
        put(row(), col(), _text(d, o + 6, o + length));
      case 0x203:
        put(row(), col(), _number(d.getFloat64(o + 6, Endian.little)));
      case 0x27E:
        put(row(), col(), _number(_rk(d.getUint32(o + 6, Endian.little))));
      case 0xBD: // several short numbers in a row
        final count = (length - 6) ~/ 6;
        for (var i = 0; i < count; i++) {
          final v = d.getUint32(o + 4 + i * 6 + 2, Endian.little);
          put(row(), col() + i, _number(_rk(v)));
        }
      case 0x06: // a formula, with the result it last had
        if (d.getUint16(o + 12, Endian.little) != 0xFFFF) {
          put(row(), col(), _number(d.getFloat64(o + 6, Endian.little)));
        } else if (d.getUint8(o + 6) == 0) {
          waiting = (row: row(), col: col());
        }
      case 0x207:
        final at = waiting;
        if (at != null) put(at.row, at.col, _text(d, o, o + length));
        waiting = null;
      case 0x0A:
        ends++;
    }
    if (kind != 0x3C) last = kind;
    p = o + length;
  }
  if (ends < 2) _damaged();
  return [for (final r in rows.keys.toList()..sort()) rows[r]!];
}
