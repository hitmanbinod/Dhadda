// What the computer's web page reads from the phone adapter: per-theme accent
// roles, the Edit Home spans the web accepts, and sliced snapshot rows.
import 'dart:convert';

import 'package:expense/store.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:expense/theme/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  final s = ExpenseStore();
  await s.load();
  s.deviceId = 'phone';
  return s;
}

dynamic _value(List<Map<String, dynamic>> rows, String id) => (rows
        .firstWhere((r) => r['t'] == 'settings' && r['id'] == id)['data']
    as Map)['value'];

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

List<dynamic> _layout(ExpenseLanDataStore data) =>
    jsonDecode(_value(data.rows(), 'homeLayout') as String) as List;

void main() {
  late ExpenseStore store;
  late ExpenseLanDataStore data;

  setUp(() async {
    store = await _store();
    data = ExpenseLanDataStore(store);
  });

  test('accent carries the roles the phone renders, in both brightnesses',
      () async {
    await store.setAccent(0xFF336699);
    final accent = _value(data.rows(), 'accent') as Map;
    // Existing keys stay for older pages.
    expect(accent['hex'], '#336699');
    expect(accent['onAccent'], isNotEmpty);
    for (final b in Brightness.values) {
      final scheme = AppColors.schemeFor(const Color(0xFF336699), b);
      // The phone paints its accent with AppColors.accent == scheme.primary.
      final colors = AppColors.resolve(seed: const Color(0xFF336699), brightness: b);
      expect(colors.accent, scheme.primary);
      final roles = accent[b.name] as Map;
      expect(roles, {
        'primary': _hex(scheme.primary),
        'onPrimary': _hex(scheme.onPrimary),
        'primaryContainer': _hex(scheme.primaryContainer),
        'onPrimaryContainer': _hex(scheme.onPrimaryContainer),
      });
    }
    // Light and dark differ: that is the point of sending both.
    expect((accent['light'] as Map)['primary'],
        isNot((accent['dark'] as Map)['primary']));
  });

  test('accent follows the wallpaper seed for the roles too', () async {
    store.materialYou = true;
    store.dynamicSeedArgb = 0xFF994433;
    final accent = _value(data.rows(), 'accent') as Map;
    expect(accent['hex'], '#994433');
    expect((accent['dark'] as Map)['primary'],
        _hex(AppColors.schemeFor(const Color(0xFF994433), Brightness.dark).primary));
  });

  test('home layout emits the web grid spans', () {
    final spans = {for (final r in _layout(data)) r['id']: r['span']};
    expect(spans, {
      'summary': 12, 'pace': 8, 'category': 4,
      'recent': 8, 'payment': 4, 'lent': 4,
    });
  });

  test('Edit Home span choices from the web round-trip; bad spans are ignored',
      () async {
    await data.applyRows([
      {
        't': 'settings',
        'id': 'homeLayout',
        'ua': DateTime.now().millisecondsSinceEpoch + 10000,
        'device_id': 'web',
        'd': 0,
        'data': {
          'value': jsonEncode([
            {'id': 'recent', 'span': 12, 'hidden': false},
            {'id': 'payment', 'span': 6, 'hidden': false},
            {'id': 'lent', 'span': 5, 'hidden': false}, // not a web span
            {'id': 'category', 'span': 6, 'hidden': true},
          ]),
        },
      },
    ]);
    final back = {for (final r in _layout(data)) r['id']: r};
    expect(back['recent']['span'], 12);
    expect(back['payment']['span'], 6);
    expect(back['lent']['span'], 4);
    expect(back['category']['span'], 6);
    expect(back['category']['hidden'], isTrue);
  });

  test('sliced rows equal the whole set, in order', () async {
    for (var i = 0; i < 25; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 10.0 + i,
        categoryId: 'food',
        date: DateTime(2026, 9, 6),
        note: 'n$i',
      );
    }
    final whole = data.rows();
    final sliced = [for (final c in data.rowChunks(7)) ...c];
    expect(jsonEncode(sliced), jsonEncode(whole));
    expect(data.rowChunks(7).length, greaterThan(3));
  });
}
