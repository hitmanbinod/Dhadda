// Large LAN frames are encoded and sealed off the UI isolate. The bytes must
// be exactly what the small-frame path produces, and the UI isolate must stay
// responsive while a 50,000-entry ledger is prepared.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:expense/sync/lan_crypto.dart';
import 'package:expense/sync/lan_seal.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> _rows(int n) => [
      for (var i = 0; i < n; i++)
        {
          't': 'txn',
          'id': 'txn-$i',
          'ua': 1700000000000 + i,
          'device_id': 'phone',
          'd': 0,
          'data': {
            'amount': 100.5 + i,
            'note': i.isEven ? 'चाय र खाजा $i' : 'Lunch "quoted" \\ $i',
            'date': '2026-09-06T10:00:00.000',
            'category': 'food',
            'tags': ['a', 'b'],
          },
        },
    ];

void main() {
  final key = Uint8List.fromList(List.generate(32, (i) => i));

  test('pieces concatenate to exactly jsonEncode of the whole payload',
      () async {
    final rows = _rows(1234);
    final chunks = [
      for (var i = 0; i < rows.length; i += 500)
        rows.sublist(i, i + 500 > rows.length ? rows.length : i + 500),
    ];
    final pieces = await encodeRowPieces('rows', chunks);
    expect(LanCrypto.concat(pieces),
        utf8.encode(jsonEncode({'rows': rows})));
    // Empty payloads stay valid JSON too.
    expect(
        utf8.decode(LanCrypto.concat(await encodeRowPieces('changed', []))),
        '{"changed":[]}');
  });

  test('background seal is byte-identical to the main-isolate path',
      () async {
    final rows = _rows(3000); // well above lanBackgroundSealBytes
    final pieces = await encodeRowPieces('rows', [rows]);
    expect(piecesLength(pieces), greaterThan(lanBackgroundSealBytes));
    const n = 7;
    final nonce = LanCrypto.nonce(lanDirPhoneToPc, n);
    final aad = LanCrypto.aad('sid-1', lanDirPhoneToPc, n);

    final bg = await sealFrame(
        key: key, nonce: nonce, aad: aad, n: n, pieces: pieces);
    final sealed = await LanCrypto.seal(
      key: key,
      nonceBytes: nonce,
      aadBytes: aad,
      plaintext: utf8.encode(jsonEncode({'rows': rows})),
    );
    expect(utf8.decode(bg),
        jsonEncode({'n': n, 'ct': LanCrypto.hex(sealed)}));
  });

  test('small frames take the inline path with the same bytes', () async {
    final rows = _rows(3);
    final pieces = await encodeRowPieces('changed', [rows]);
    expect(piecesLength(pieces), lessThan(lanBackgroundSealBytes));
    final nonce = LanCrypto.nonce(lanDirPhoneToPc, 1);
    final aad = LanCrypto.aad('s', lanDirPhoneToPc, 1);
    final body = await sealFrame(
        key: key, nonce: nonce, aad: aad, n: 1, pieces: pieces);
    final sealed = await LanCrypto.seal(
      key: key,
      nonceBytes: nonce,
      aadBytes: aad,
      plaintext: utf8.encode(jsonEncode({'changed': rows})),
    );
    expect(utf8.decode(body), jsonEncode({'n': 1, 'ct': LanCrypto.hex(sealed)}));
  });

  test('50,000 entries: the UI isolate is not blocked', () async {
    final rows = _rows(50000);

    // Longest gap between event-loop turns while [work] runs.
    Future<int> maxGapMs(Future<void> Function() work) async {
      var last = Stopwatch()..start();
      var worst = 0;
      final probe = Timer.periodic(const Duration(milliseconds: 1), (_) {
        final gap = last.elapsedMilliseconds;
        if (gap > worst) worst = gap;
        last = Stopwatch()..start();
      });
      await work();
      probe.cancel();
      // The final stretch up to completion counts as well.
      return worst > last.elapsedMilliseconds ? worst : last.elapsedMilliseconds;
    }

    // Before: encode, seal and hex on the UI isolate, as the old path did.
    final nonce = LanCrypto.nonce(lanDirPhoneToPc, 1);
    final aad = LanCrypto.aad('s', lanDirPhoneToPc, 1);
    var legacyFrame = '';
    final sw1 = Stopwatch()..start();
    final before = await maxGapMs(() async {
      final sealed = await LanCrypto.seal(
        key: key,
        nonceBytes: nonce,
        aadBytes: aad,
        plaintext: utf8.encode(jsonEncode({'rows': rows})),
      );
      legacyFrame = jsonEncode({'n': 1, 'ct': LanCrypto.hex(sealed)});
    });
    final beforeTotal = sw1.elapsedMilliseconds;

    // After: slices on the UI isolate, seal and hex on a background isolate.
    late Uint8List body;
    final sw2 = Stopwatch()..start();
    final after = await maxGapMs(() async {
      final pieces = await encodeRowPieces('rows', [
        for (var i = 0; i < rows.length; i += lanRowChunk)
          rows.sublist(i, i + lanRowChunk),
      ]);
      body = await sealFrame(
          key: key, nonce: nonce, aad: aad, n: 1, pieces: pieces);
    });
    final afterTotal = sw2.elapsedMilliseconds;

    // ignore: avoid_print
    print('50k entries (frame ${(body.length / 1e6).toStringAsFixed(1)} MB): '
        'UI-isolate max stall before=${before}ms (total ${beforeTotal}ms), '
        'after=${after}ms (total ${afterTotal}ms)');
    expect(utf8.decode(body), legacyFrame);
    expect(after, lessThan(100));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
