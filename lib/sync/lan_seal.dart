// Sealing large LAN frames off the UI isolate.
//
// A full ledger is ~13 MB of JSON. Encoding it, running ChaCha20-Poly1305
// over it and hex-encoding the result would hold the UI isolate for seconds,
// so the heavy steps run on a short-lived background isolate and the UI
// isolate only slices rows into small JSON pieces (yielding between them).
// The bytes on the wire are identical to the small-frame path in
// [LanCrypto.seal]: `{"n":N,"ct":"<hex(ciphertext||tag)>"}`.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'lan_crypto.dart';

/// Rows per slice: small enough that building and encoding one slice stays
/// well under a frame on the phone.
const int lanRowChunk = 500;

/// Plaintexts above this size are sealed on a background isolate.
const int lanBackgroundSealBytes = 96 * 1024;

/// Row count above which a broadcast is encoded in slices.
const int lanSliceRows = 300;

final JsonUtf8Encoder _json = JsonUtf8Encoder();

Future<void> _yieldToEventLoop() => Future<void>.delayed(Duration.zero);

/// `{"<field>":[row,row,...]}` as UTF-8 pieces, equal byte for byte to
/// `utf8.encode(jsonEncode({field: rows}))` once concatenated. [chunks] may
/// build each slice lazily; the event loop runs between slices.
Future<List<Uint8List>> encodeRowPieces(
  String field,
  Iterable<List<Map<String, dynamic>>> chunks,
) async {
  final pieces = <Uint8List>[
    Uint8List.fromList(utf8.encode('{"$field":[')),
  ];
  var first = true;
  for (final chunk in chunks) {
    if (chunk.isEmpty) continue;
    final bytes = _json.convert(chunk) as Uint8List;
    // Drop the surrounding [ ] so slices can be joined with commas.
    final inner = Uint8List.sublistView(bytes, 1, bytes.length - 1);
    pieces.add(first ? inner : _withComma(inner));
    first = false;
    await _yieldToEventLoop();
  }
  pieces.add(Uint8List.fromList(utf8.encode(']}')));
  return pieces;
}

Uint8List _withComma(Uint8List inner) {
  final out = Uint8List(inner.length + 1);
  out[0] = 0x2C;
  out.setRange(1, out.length, inner);
  return out;
}

int piecesLength(List<Uint8List> pieces) {
  var n = 0;
  for (final p in pieces) {
    n += p.length;
  }
  return n;
}

/// Frame body bytes for [plaintext]: `{"n":n,"ct":"<hex>"}`.
Uint8List _frameBody(int n, Uint8List sealed) {
  final head = utf8.encode('{"n":$n,"ct":"');
  final out = Uint8List(head.length + sealed.length * 2 + 2);
  out.setRange(0, head.length, head);
  const digits = '0123456789abcdef';
  final table = Uint8List.fromList(digits.codeUnits);
  var o = head.length;
  for (final b in sealed) {
    out[o++] = table[b >> 4];
    out[o++] = table[b & 0x0F];
  }
  out[o++] = 0x22; // "
  out[o] = 0x7D; // }
  return out;
}

Future<TransferableTypedData> _sealJob(
  Uint8List key,
  Uint8List nonce,
  Uint8List aad,
  int n,
  TransferableTypedData plaintext,
) async {
  final plain = plaintext.materialize().asUint8List();
  final sealed = await LanCrypto.seal(
    key: key,
    nonceBytes: nonce,
    aadBytes: aad,
    plaintext: plain,
  );
  return TransferableTypedData.fromList([_frameBody(n, sealed)]);
}

/// Seals [pieces] (concatenated) and returns the UTF-8 body of the
/// `{"n":..,"ct":..}` frame. Above [lanBackgroundSealBytes] the sealing and
/// hex encoding run on a background isolate; the UI isolate only copies the
/// pieces into a transferable buffer.
Future<Uint8List> sealFrame({
  required Uint8List key,
  required Uint8List nonce,
  required Uint8List aad,
  required int n,
  required List<Uint8List> pieces,
}) async {
  if (piecesLength(pieces) <= lanBackgroundSealBytes) {
    final sealed = await LanCrypto.seal(
      key: key,
      nonceBytes: nonce,
      aadBytes: aad,
      plaintext: pieces.length == 1
          ? pieces.first
          : LanCrypto.concat(pieces),
    );
    return _frameBody(n, sealed);
  }
  final transfer = TransferableTypedData.fromList(pieces);
  final result =
      await Isolate.run(() => _sealJob(key, nonce, aad, n, transfer));
  return result.materialize().asUint8List();
}
