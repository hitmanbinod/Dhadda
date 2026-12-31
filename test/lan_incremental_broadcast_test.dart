// The computer-facing LAN broadcast sends only the records that changed, at a
// cost that follows the change count rather than the ledger size, and the
// phone is the single source of the glyphs the web draws.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_server.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:expense/sync/sync_v2.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/category_emoji.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  final s = ExpenseStore();
  await s.load();
  s.deviceId = 'phone';
  return s;
}

Future<String> _add(ExpenseStore s, String note, {double amount = 10}) async {
  await s.addTransaction(
    type: 'expense',
    amount: amount,
    categoryId: 'food',
    date: DateTime(2026, 9, 6),
    note: note,
  );
  return s.transactions.firstWhere((t) => t.note == note).id;
}

List<Map<String, dynamic>> _of(List<Map<String, dynamic>> rows, String t) =>
    rows.where((r) => r['t'] == t).toList();

Map<String, dynamic> _setting(List<Map<String, dynamic>> rows, String id) =>
    rows.firstWhere((r) => r['t'] == 'settings' && r['id'] == id);

void main() {
  late ExpenseStore store;
  late ExpenseLanDataStore data;

  setUp(() async {
    store = await _store();
    data = ExpenseLanDataStore(store);
    data.markAllSent();
  });

  test('nothing changed: nothing is sent', () {
    expect(data.takeChangedRows(), isEmpty);
    expect(data.takeChangedRows(), isEmpty);
  });

  test('add sends exactly the new record', () async {
    final id = await _add(store, 'tea');
    final rows = data.takeChangedRows();
    expect(rows.map((r) => '${r['t']}/${r['id']}'), ['txn/$id']);
    expect(rows.single['d'], 0);
    expect((rows.single['data'] as Map)['note'], 'tea');
    expect(data.takeChangedRows(), isEmpty);
  });

  test('edit sends the record with a higher revision', () async {
    final id = await _add(store, 'tea');
    final first = data.takeChangedRows().single;
    await store.updateTransaction(id, amount: 99);
    final rows = data.takeChangedRows();
    expect(rows, hasLength(1));
    expect(rows.single['id'], id);
    expect(rows.single['ua'] as int, greaterThan(first['ua'] as int));
    expect((rows.single['data'] as Map)['amount'], 99);
  });

  test('delete sends a tombstone, undo sends the live record again', () async {
    final id = await _add(store, 'tea');
    data.takeChangedRows();
    final txn = store.transactions.firstWhere((t) => t.id == id);

    await store.deleteTransaction(id);
    final gone = data.takeChangedRows();
    expect(gone, hasLength(1));
    expect(gone.single['id'], id);
    expect(gone.single['d'], 1);

    await store.restoreTransaction(txn);
    final back = data.takeChangedRows();
    expect(back, hasLength(1));
    expect(back.single['id'], id);
    expect(back.single['d'], 0);
    expect(back.single['ua'] as int, greaterThan(gone.single['ua'] as int));
    expect(data.takeChangedRows(), isEmpty);
  });

  test('category reorder reaches the computer', () async {
    final order = store.categories.map((c) => c.id).toList();
    await store.moveCategory(order[0], 1);
    final rows = _of(data.takeChangedRows(), 'cat');
    expect(rows.map((r) => r['id']), containsAll([order[0], order[1]]));
    for (final r in rows) {
      final pos = store.categories.indexWhere((c) => c.id == r['id']);
      expect((r['data'] as Map)['sortOrder'], pos);
    }
  });

  test('an order change that bumps no revision still reaches the computer',
      () async {
    // Some reorders change the stored position without bumping a revision;
    // the ordered types are compared by content, so they still go out.
    final before = store.recordRevisions.map((k, v) => MapEntry(k, v.rev));
    store.accounts = [
      for (var i = store.accounts.length - 1; i >= 0; i--)
        store.accounts[i].copyWith(sortOrder: store.accounts.length - 1 - i),
    ];
    final after = store.recordRevisions.map((k, v) => MapEntry(k, v.rev));
    expect(after, before, reason: 'no revision may move in this scenario');
    final rows = _of(data.takeChangedRows(), 'acct');
    expect(rows, isNotEmpty);
    expect((rows.first['data'] as Map)['sortOrder'], isA<int>());
    expect(data.takeChangedRows(), isEmpty);
  });

  test('a record adopted from a peer merge reaches the computer', () async {
    await store.importSnapshotV2(V2Snapshot(
      deviceId: 'pc',
      deviceName: 'PC',
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      records: [
        SyncRecord(
          type: SyncType.txn,
          id: 'peer-1',
          rev: 3,
          by: 'pc',
          data: const Txn(
            id: 'peer-1',
            type: 'expense',
            amount: 5,
            categoryId: 'food',
            date: 1,
          ).toJson(),
        ),
      ],
    ).encode());
    final rows = data.takeChangedRows();
    expect(rows.map((r) => '${r['t']}/${r['id']}'), contains('txn/peer-1'));
    expect(data.takeChangedRows(), isEmpty);
  });

  test('settings change sends settings rows and no records', () async {
    await store.setAccent(0xFFC62828);
    var rows = data.takeChangedRows();
    expect(_of(rows, 'txn'), isEmpty);
    expect(rows.every((r) => r['t'] == 'settings'), isTrue);
    expect(((_setting(rows, 'accent')['data'] as Map)['value'] as Map)['hex'],
        '#C62828');

    await store.setThemeMode('dark');
    rows = data.takeChangedRows();
    expect((_setting(rows, 'themeMode')['data'] as Map)['value'], 'dark');
    expect(data.takeChangedRows(), isEmpty);
  });

  test('settings revisions are strictly increasing', () async {
    await store.setThemeMode('dark');
    final a = _setting(data.takeChangedRows(), 'themeMode')['ua'] as int;
    await store.setThemeMode('light');
    final b = _setting(data.takeChangedRows(), 'themeMode')['ua'] as int;
    expect(b, greaterThan(a));
  });

  test('accent follows the wallpaper seed while Match wallpaper is on',
      () async {
    store.materialYou = true;
    store.dynamicSeedArgb = 0xFF336699;
    final rows = data.takeChangedRows();
    final accent = (_setting(rows, 'accent')['data'] as Map)['value'] as Map;
    expect(accent['hex'], '#336699');
  });

  test('a push from the computer is applied and echoed to others', () async {
    final id = await _add(store, 'tea');
    data.takeChangedRows();
    final cur = data.rowsFor([
      {'t': 'txn', 'id': id}
    ]).single;
    final edited = {
      ...cur,
      'ua': (cur['ua'] as int) + 5,
      'device_id': 'lan-computer',
      'data': {...(cur['data'] as Map<String, dynamic>), 'note': 'from pc'},
    };
    await data.applyRows([edited]);
    expect(store.transactions.firstWhere((t) => t.id == id).note, 'from pc');
    final echoed = data.takeChangedRows();
    expect(echoed.map((r) => r['id']), contains(id));
    expect(data.rowsFor([edited]).single['ua'], edited['ua']);
  });

  test('push resolution only touches the pushed records', () async {
    for (var i = 0; i < 20; i++) {
      await _add(store, 'n$i');
    }
    final id = store.transactions.first.id;
    final rows = data.rowsFor([
      {'t': 'txn', 'id': id}
    ]);
    expect(rows, hasLength(1));
  });

  test('glyphs and theme mode ride the settings rows', () {
    final rows = data.rows();
    expect((_setting(rows, 'themeMode')['data'] as Map)['value'], 'system');
    final glyphs = jsonDecode(
            (_setting(rows, 'glyphs')['data'] as Map)['value'] as String)
        as Map<String, dynamic>;
    final cats = glyphs['categories'] as Map<String, dynamic>;
    for (final c in store.categories) {
      final g = cats[c.id] as Map<String, dynamic>;
      expect(g['cp'] is int || g['emoji'] is String, isTrue, reason: c.id);
      expect(g['color'], c.color);
    }
    final food = cats['food'] as Map<String, dynamic>;
    expect(food['cp'], renderIcon(store.categories.firstWhere((c) => c.id == 'food')
        .iconData).codePoint);
    final accounts = glyphs['accounts'] as Map<String, dynamic>;
    for (final l in store.ledgers()) {
      expect(accounts.containsKey(l.id), isTrue);
    }
    final ui = glyphs['ui'] as Map<String, dynamic>;
    expect(ui['add'], AppIcons.add.codePoint);
    expect(ui['chevronDown'], AppIcons.chevronDown.codePoint);
    expect(((ui['nav'] as Map)['home'] as Map)['open'],
        AppIcons.tabs.first.open.codePoint);
  });

  test('emoji categories ship the emoji, not a code point', () async {
    // Emoji live in CategoryEmoji (settings), set by the phone's editor.
    final id = store.categories.first.id;
    CategoryEmoji.values[id] = '🍜';
    addTearDown(() => CategoryEmoji.values.remove(id));
    final glyphs = jsonDecode(
            (_setting(data.rows(), 'glyphs')['data'] as Map)['value'] as String)
        as Map<String, dynamic>;
    final g = (glyphs['categories'] as Map)[id] as Map<String, dynamic>;
    expect(g['emoji'], '🍜');
    expect(g.containsKey('cp'), isFalse);
  });

  group('50,000 transactions', () {
    test('per-change cost is small; snapshot is measured', () async {
      final records = <SyncRecord>[
        for (var i = 0; i < 50000; i++)
          SyncRecord(
            type: SyncType.txn,
            id: 'bulk-$i',
            rev: 1,
            by: 'pc',
            data: Txn(
              id: 'bulk-$i',
              type: 'expense',
              amount: i + 1.0,
              categoryId: 'food',
              date: DateTime(2026, 1, 1).millisecondsSinceEpoch + i * 1000,
              note: 'bulk $i',
            ).toJson(),
          ),
      ];
      await store.importSnapshotV2(V2Snapshot(
        deviceId: 'pc',
        deviceName: 'PC',
        exportedAt: DateTime.now().toUtc().toIso8601String(),
        records: records,
      ).encode());
      expect(store.transactions.length, greaterThanOrEqualTo(50000));
      data.markAllSent();

      // Initial snapshot (served once per connection).
      final sw = Stopwatch()..start();
      final snapshot = data.rows();
      final snapMs = sw.elapsedMilliseconds;
      sw.reset();
      final encoded = jsonEncode(snapshot);
      final encMs = sw.elapsedMilliseconds;
      // ignore: avoid_print
      print('SNAPSHOT 50k: rows() ${snapMs}ms, jsonEncode ${encMs}ms '
          '(${(encoded.length / 1e6).toStringAsFixed(1)} MB)');

      // For comparison: what every broadcast cost before (full export,
      // decode, then an encode of every row to diff it).
      sw.reset();
      final oldRows = (jsonDecode(store.exportSnapshotV2())['records'] as List);
      for (final r in oldRows) {
        jsonEncode(r);
      }
      // ignore: avoid_print
      print('OLD PATH per broadcast at 50k: ${sw.elapsedMilliseconds}ms');

      // Idle broadcast: the pass over the revision index.
      final idle = <int>[];
      for (var i = 0; i < 20; i++) {
        final t = Stopwatch()..start();
        final rows = data.takeChangedRows();
        idle.add(t.elapsedMicroseconds);
        expect(rows, isEmpty);
      }
      idle.sort();

      // Broadcast after one save.
      final one = <int>[];
      for (var i = 0; i < 10; i++) {
        final id = await _add(store, 'live$i');
        final t = Stopwatch()..start();
        final rows = data.takeChangedRows();
        one.add(t.elapsedMicroseconds);
        expect(rows.map((r) => r['id']), [id]);
      }
      one.sort();
      // ignore: avoid_print
      print('BROADCAST 50k: idle median ${idle[idle.length ~/ 2] / 1000}ms '
          '(max ${idle.last / 1000}ms); after one add median '
          '${one[one.length ~/ 2] / 1000}ms (max ${one.last / 1000}ms)');
      // Generous bounds: the point is "milliseconds, not the ~seconds of a
      // full encode/decode", without being flaky on a loaded machine.
      expect(idle[idle.length ~/ 2], lessThan(100000));
      expect(one[one.length ~/ 2], lessThan(150000));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });

  group('phone glyph assets', () {
    late LanServer server;
    late HttpClient http;

    setUp(() async {
      server = LanServer(
        data: MemoryLanDataStore(),
        options: LanServerOptions(
          port: 0,
          allowLoopback: true,
          assetLoader: (name) async => switch (name) {
            'fonts/MaterialIcons-Regular.otf' ||
            'assets/fonts/DhaddaIcons.ttf' =>
              Uint8List.fromList([0x4F, 0x54, 0x54, 0x4F, 1, 2, 3]),
            'assets/icons/account_all.svg' =>
              Uint8List.fromList(utf8.encode('<svg/>')),
            _ => null,
          },
        ),
      );
      await server.start();
      http = HttpClient();
    });

    tearDown(() async {
      http.close(force: true);
      await server.stop();
    });

    Future<HttpClientResponse> get(String path) async {
      final req = await http.getUrl(Uri.parse('${server.baseUrl}$path'));
      return req.close();
    }

    test('the app\'s own icon font is served', () async {
      final res = await get('/fonts/DhaddaIcons.ttf');
      expect(res.statusCode, 200);
      expect(res.headers.contentType?.mimeType, 'font/ttf');
      await res.drain<void>();
    });

    test('the icon font is public, revalidated, with a font CSP', () async {
      final res = await get('/fonts/MaterialIcons-Regular.otf');
      expect(res.statusCode, 200);
      expect(res.headers.contentType?.mimeType, 'font/otf');
      // Not versioned per build, so it revalidates instead of caching forever.
      expect(res.headers.value('cache-control'), 'no-cache');
      expect(res.headers.value('etag'), isNotNull);
      expect(res.headers.value('content-security-policy'),
          contains("font-src 'self'"));
      final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
      expect(bytes.take(4), [0x4F, 0x54, 0x54, 0x4F]);
    });

    test('the All Accounts svg is served; other asset paths are not', () async {
      final ok = await get('/icons/account_all.svg');
      expect(ok.statusCode, 200);
      expect(ok.headers.contentType?.mimeType, 'image/svg+xml');
      await ok.drain<void>();
      final other = await get('/icons/../pubspec.yaml');
      expect(other.headers.contentType?.mimeType, isNot('font/otf'));
      await other.drain<void>();
    });
  });
}
