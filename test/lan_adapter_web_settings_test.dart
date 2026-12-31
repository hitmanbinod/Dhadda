// What the computer's web page reads from the phone adapter: per-theme accent
// roles, the Edit Home spans the web accepts, and sliced snapshot rows.
import 'dart:convert';
import 'dart:io';

import 'package:expense/models.dart';
import 'package:expense/category_rules.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/dhadda_icons.g.dart';
import 'package:expense/theme/category_emoji.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/emoji_picker.dart' show kEmojiPages;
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

  test('currency symbol is the one the phone shows', () async {
    expect(_value(data.rows(), 'currencySymbol'), 'रू');
    await store.setCurrency('INR');
    expect(_value(data.rows(), 'currencySymbol'), '₹');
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

  test('Edit Home spans survive an app restart, and a corrupt value is ignored',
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
          ]),
        },
      },
    ]);
    expect(store.homeSpans, {'recent': 12, 'payment': 6});
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // Same preferences, new store: what the owner picked is still there.
    final reopened = ExpenseStore();
    await reopened.load();
    expect(reopened.homeSpans, {'recent': 12, 'payment': 6});
    final spans = {
      for (final r in jsonDecode(
        _value(ExpenseLanDataStore(reopened).rows(), 'homeLayout') as String,
      ) as List)
        r['id']: r['span'],
    };
    expect(spans['recent'], 12);
    expect(spans['payment'], 6);
    expect(spans['category'], 4); // untouched cards keep their default

    // A fresh install has none, and a bad stored value never throws.
    expect((await _store()).homeSpans, isEmpty);
    SharedPreferences.setMockInitialValues({'home_spans_v1': 'not json'});
    final broken = ExpenseStore();
    await broken.load();
    expect(broken.homeSpans, isEmpty);
  });

  test('the pickers the web offers are the phone pickers, from the same consts',
      () async {
    final pick = jsonDecode(_value(data.rows(), 'glyphs') as String)['pick']
        as Map<String, dynamic>;
    expect(pick['colors'], kColorChoices);
    expect(pick['emoji'], kEmojiPages);
    final pages = pick['categoryIcons'] as List;
    expect(pages.length, kCategoryIconPages.length);
    for (var i = 0; i < pages.length; i++) {
      expect(
        [for (final e in pages[i] as List) e['v']],
        [for (final icon in kCategoryIconPages[i]) icon.codePoint],
      );
      expect(
        [for (final e in pages[i] as List) e['cp']],
        [for (final icon in kCategoryIconPages[i]) renderIcon(icon).codePoint],
      );
    }
    expect([for (final e in pick['iconChoices'] as List) e['v']],
        [for (final icon in kIconChoices) icon.codePoint]);
    expect(
      [
        for (final page in pick['accountIcons'] as List)
          for (final e in page as List) e['key'],
      ],
      [for (final e in kAccountIconChoices) e.key],
    );
    // Payment tiles draw the phone's renderPaymentIcon per method type.
    final payment = jsonDecode(_value(data.rows(), 'glyphs') as String)['payment']
        as Map<String, dynamic>;
    for (final t in ['cash', 'bank', 'card', 'wallet', 'other']) {
      expect(payment[t], renderPaymentIcon(t).codePoint);
    }
    final ui = jsonDecode(_value(data.rows(), 'glyphs') as String)['ui']
        as Map<String, dynamic>;
    // All Accounts is the custom SVG the server serves, not a code point.
    expect(ui['accountAll'], '/icons/account_all.svg');
    expect(ui['archive'], AppIcons.archive.codePoint);
    expect(ui['merge'], AppIcons.merge.codePoint);
    expect(ui['dragHandle'], AppIcons.dragHandle.codePoint);
    // The Add drawer's Details card icons are the phone's add_screen.dart ones.
    expect(ui['time'], AppIcons.time.codePoint);
    expect(ui['merchant'], AppIcons.merchant.codePoint);
    expect(ui['event'], AppIcons.event.codePoint);
    expect(ui['note'], AppIcons.note.codePoint);
    expect(ui['ledger'], AppIcons.account.codePoint);
    final tabs = ui['nav'] as Map<String, dynamic>;
    expect(tabs.keys, ['home', 'history', 'insights', 'ledger']);
    expect((tabs['ledger'] as Map)['rest'], AppIcons.tabs[3].rest.codePoint);
    expect((tabs['ledger'] as Map)['open'], AppIcons.tabs[3].open.codePoint);
    // Lets tool/web_dev_server.dart show the same icons without copying them.
    File('.dart_tool/web_dev_glyphs.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({
        'ui': ui,
        'payment': payment,
        'pick': pick,
        'art': {
          for (final code in kDhaddaArt.keys)
            '$code': renderIcon(kDhaddaArt[code]!).codePoint,
        },
      }));
  });

  test('a category emoji sent by the computer is stored like the phone does',
      () async {
    final id = await store.addCategory('Snacks');
    await data.applyRows([
      {
        't': 'settings',
        'id': 'categoryEmoji',
        'ua': DateTime.now().millisecondsSinceEpoch + 10000,
        'device_id': 'web',
        'd': 0,
        'data': {
          'value': {id: '\u{1F37F}', 'no_such_category': 'x'},
        },
      },
    ]);
    expect(store.categoryEmoji, {id: '\u{1F37F}'});
    expect(CategoryEmoji.of(id), '\u{1F37F}');
    final glyphs = jsonDecode(_value(data.rows(), 'glyphs') as String);
    expect(glyphs['categories'][id]['emoji'], '\u{1F37F}');
    // An empty value clears it (the phone's "pick an icon instead").
    await data.applyRows([
      {
        't': 'settings',
        'id': 'categoryEmoji',
        'ua': DateTime.now().millisecondsSinceEpoch + 20000,
        'device_id': 'web',
        'd': 0,
        'data': {
          'value': {id: ''},
        },
      },
    ]);
    expect(store.categoryEmoji, isEmpty);
  });

  Map<String, dynamic> settingRow(String id, Object value) => {
        't': 'settings',
        'id': id,
        'ua': DateTime.now().millisecondsSinceEpoch + 50000,
        'device_id': 'web',
        'd': 0,
        'data': {'value': value},
      };

  test('Customize insights goes out as the phone list and comes back', () async {
    expect(_value(data.rows(), 'insightLayout'),
        encodeInsightLayout(store.insightLayout));
    final out = jsonDecode(_value(data.rows(), 'insightLayout') as String) as List;
    expect(out.length, InsightCard.values.length);
    expect(out.first, {'id': 'summary', 'visible': true});

    // The computer re-orders four cards and hides one; the phone-only cards
    // it did not name keep their place after them (normalize appends them).
    await data.applyRows([
      settingRow(
        'insightLayout',
        jsonEncode([
          {'id': 'loans', 'visible': true},
          {'id': 'no_such_card', 'visible': true},
          {'id': 'summary', 'visible': false},
          {'id': 'rhythm', 'visible': true},
          {'id': 'whereItWent', 'visible': true},
        ]),
      ),
    ]);
    final ids = [for (final s in store.insightLayout) s.card.id];
    expect(ids.take(4), ['loans', 'summary', 'rhythm', 'whereItWent']);
    expect(ids.length, InsightCard.values.length);
    expect(store.insightLayout[1].visible, isFalse);
    // Back out, in the new order.
    final back = jsonDecode(_value(data.rows(), 'insightLayout') as String) as List;
    expect([for (final r in back) r['id']].take(4),
        ['loans', 'summary', 'rhythm', 'whereItWent']);
    expect(back[1]['visible'], isFalse);

    // Nothing usable (not a list, no known card): ignored, not reset.
    await data.applyRows([settingRow('insightLayout', 'not json')]);
    await data.applyRows([
      settingRow('insightLayout', jsonEncode([{'id': 'nope', 'visible': true}])),
    ]);
    expect([for (final s in store.insightLayout) s.card.id].first, 'loans');

    // Reset to default from the computer sends the phone's own default list.
    await data.applyRows([
      settingRow('insightLayout', encodeInsightLayout(defaultInsightLayout())),
    ]);
    expect(store.insightLayout, defaultInsightLayout());
  });

  test('Auto-category rules go out in order and the computer\'s list is cleaned',
      () async {
    await store.addCategoryRule(text: 'Coffee  Shop', categoryId: 'food');
    await store.addCategoryRule(
        text: 'bus', categoryId: 'travel', type: 'expense');
    final out = jsonDecode(_value(data.rows(), 'categoryRules') as String) as List;
    expect([for (final r in out) r['text']], ['coffee shop', 'bus']);
    expect(out[1]['type'], 'expense');

    final first = store.categoryRules.first.id;
    await data.applyRows([
      settingRow(
        'categoryRules',
        jsonEncode([
          {'id': 'w1', 'text': '  Uber  ', 'categoryId': 'travel', 'type': 'income', 'enabled': true},
          {'id': 'w2', 'text': 'x', 'categoryId': 'food'}, // too short
          {'id': 'w3', 'text': 'rent', 'categoryId': ''}, // no category
          {'id': 'w1', 'text': 'dup id', 'categoryId': 'food'}, // repeated id
          {'id': first, 'text': 'tea', 'categoryId': 'food', 'type': 'bogus', 'enabled': false},
        ]),
      ),
    ]);
    expect([for (final r in store.categoryRules) r.text], ['uber', 'tea']);
    expect(store.categoryRules[0].type, CategoryRuleType.income);
    expect(store.categoryRules[1].type, CategoryRuleType.any);
    expect(store.categoryRules[1].enabled, isFalse);
    // The phone's own matcher uses the list the computer sent.
    expect(store.categoryRuleFor('Uber ride', 'income')?.categoryId, 'travel');
    expect(store.categoryRuleFor('Uber ride', 'expense'), isNull);

    // Garbage is ignored.
    await data.applyRows([settingRow('categoryRules', '{"a":1}')]);
    expect(store.categoryRules.length, 2);
    // An empty list clears the rules.
    await data.applyRows([settingRow('categoryRules', '[]')]);
    expect(store.categoryRules, isEmpty);
  });
}
