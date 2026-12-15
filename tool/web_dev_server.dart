// Debug tool (not shipped): runs the real LanServer on loopback with fake data
// so the computer dashboard in webapp/ can be developed without a phone.
//
//   dart run tool/web_dev_server.dart
//
// Environment:
//   WEB_DEV_PORT     port (default 8791)
//   WEB_DEV_ENTRIES  number of transactions (default 2000, 50000 is fine)
//   WEB_DEV_TICK_MS  when set, broadcast WEB_DEV_BURST (default 1) changed
//                    entries every tick, to exercise live updates
//   WEB_DEV_MODE     themeMode setting: system | light | dark (default system)
//   WEB_DEV_CAL      calendarSystem setting: ad | bs (default ad)
//   WEB_DEV_LOG      file that receives one JSON line per row the computer
//                    pushes (what reached the "phone"), for write tests
//   WEB_DEV_LOANS    0 = no loans (empty Ledger, folded Lent out line)
//   WEB_DEV_FLIP_MS  when set, cycle themeMode (dark, light, system) and flip
//                    calendarSystem every tick, to test live settings
//
// Serves webapp/ straight from disk (edits show on reload), the Material icon
// font from the Flutter SDK cache, and assets/icons/nav_*.svg, through the
// same LanServer code paths the phone uses. It approves a pairing request as
// soon as the typed code proof is valid (the "Allow" tap on the phone).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:expense/sync/lan_server.dart';

const _day = 86400000;

// ARGB colours of the seed categories (lib/models.dart).
const _cFood = 0xFFEF6C00;
const _cTravel = 0xFF1565C0;
const _cFuel = 0xFF795548;
const _cRent = 0xFF6A1B9A;
const _cShopping = 0xFFC2185B;
const _cBills = 0xFF00838F;
const _cHealth = 0xFF2E7D32;
const _cOther = 0xFF607D8B;
const _cCoffee = 0xFF8D6E63;
const _cGym = 0xFFD84315;
const _cSalary = 0xFF2E7D32;
const _cGift = 0xFFAD1457;
const _cBonus = 0xFFF9A825;

class _Cat {
  final String id, name, type;
  final int color, cp;
  final String? emoji, symbol;
  const _Cat(
    this.id,
    this.name,
    this.type,
    this.color,
    this.cp, {
    this.emoji,
    this.symbol,
  });
}

const _cats = <_Cat>[
  _Cat('food', 'Food', 'expense', _cFood, 0xe532), // restaurant
  _Cat('travel', 'Travel', 'expense', _cTravel, 0xe1d5), // directions_bus
  _Cat('fuel', 'Fuel', 'expense', _cFuel, 0xe394), // local_gas_station
  _Cat('rent', 'Rent', 'expense', _cRent, 0xe318), // home
  _Cat('shopping', 'Shopping', 'expense', _cShopping, 0xe59c), // shopping_cart
  _Cat('bills', 'Bills', 'expense', _cBills, 0xe50d), // receipt_long
  _Cat('health', 'Health', 'expense', _cHealth, 0xe396), // local_hospital
  _Cat('coffee', 'Coffee', 'expense', _cCoffee, 0xe148, emoji: '☕'),
  _Cat('gym', 'Gym', 'expense', _cGym, 0xe148, emoji: '\u{1F4AA}'),
  _Cat('other', 'Other', 'expense', _cOther, 0xe148), // category
  _Cat(
    'income_salary',
    'Salary',
    'income',
    _cSalary,
    0xe041,
    symbol: 'रू',
  ), // account_balance_wallet
  _Cat('income_gift', 'Gift', 'income', _cGift, 0xe13e), // card_giftcard
  _Cat('income_bonus', 'Bonus', 'income', _cBonus, 0xe22c), // emoji_events
  _Cat('income_other', 'Other', 'income', _cOther, 0xe148),
];

const _events = <List<Object>>[
  ['ev_pokhara', 'Pokhara trip', 0xFF1565C0, 0xe1d5],
  ['ev_wedding', 'Cousin wedding', 0xFFAD1457, 0xe149],
  ['ev_dashain', 'Dashain', 0xFFEF6C00, 0xe13e],
];

const _notes = {
  'food': [
    'Momo',
    'Dal bhat',
    'Lunch',
    'Groceries',
    'Dinner out',
    'Thakali set',
  ],
  'travel': ['Bus fare', 'Taxi', 'Pathao ride', 'Micro'],
  'fuel': ['Petrol', 'Petrol 5L'],
  'rent': ['Room rent'],
  'shopping': ['Shirt', 'Shoes', 'Headphones', 'Daraz order', 'Bag'],
  'bills': ['Electricity', 'Internet', 'Water', 'Mobile top-up'],
  'health': ['Pharmacy', 'Doctor visit', 'Checkup'],
  'coffee': ['Flat white', 'Chiya', 'Cold coffee'],
  'gym': ['Gym fee', 'Protein'],
  'other': ['Misc', 'Stationery', 'Haircut', ''],
  'income_salary': ['Salary'],
  'income_gift': ['Birthday gift'],
  'income_bonus': ['Festival bonus'],
  'income_other': ['Freelance', 'Refund'],
};

int _ua = 1700000000000;

Map<String, dynamic> _row(
  String t,
  String id,
  Map<String, dynamic> data, {
  String? parent,
}) {
  return {
    't': t,
    'id': id,
    'ua': ++_ua,
    'device_id': 'dev-phone',
    'd': 0,
    'data': data,
    'parent': ?parent,
  };
}

Map<String, dynamic> _txn(Random rnd, int i, int nowMs, int span) {
  final r = rnd.nextDouble();
  final income = r < 0.03;
  final pool = income
      ? _cats.where((c) => c.type == 'income').toList()
      : _cats.where((c) => c.type == 'expense').toList();
  // Skew expense categories: food/travel most common.
  final c = income
      ? pool[min(
          pool.length - 1,
          (rnd.nextDouble() * rnd.nextDouble() * pool.length).floor(),
        )]
      : pool[(pow(rnd.nextDouble(), 1.6) * pool.length).floor()];
  final notes = _notes[c.id]!;
  final base = switch (c.id) {
    'rent' => 12000.0,
    'income_salary' => 60000.0,
    'income_bonus' => 20000.0,
    'bills' => 900.0,
    'shopping' => 2200.0,
    'coffee' => 180.0,
    'food' => 380.0,
    'fuel' => 1200.0,
    _ => 500.0,
  };
  var amount = base * (0.4 + rnd.nextDouble() * 1.4);
  amount = rnd.nextInt(5) == 0
      ? (amount * 100).roundToDouble() / 100
      : amount.roundToDouble();
  if (amount < 10) amount = 10;
  final date = nowMs - (rnd.nextDouble() * span).floor();
  final modes = ['cash', 'bank', 'card', 'ewallet'];
  return {
    'id': 't${i.toRadixString(36).padLeft(6, '0')}',
    'type': income ? 'income' : 'expense',
    'amount': amount,
    'categoryId': c.id,
    'date': date,
    'note': notes[rnd.nextInt(notes.length)],
    'mode': modes[rnd.nextInt(10) < 4 ? 0 : 1 + rnd.nextInt(3)],
    'accountId': '',
    'projectId': rnd.nextInt(40) == 0 ? _events[rnd.nextInt(3)][0] : '',
    'ledgerId': rnd.nextInt(5) == 0 ? 'ledger_business' : 'ledger_personal',
  };
}

String _hex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

List<Map<String, dynamic>> _seed(
  int entries,
  String mode,
  String cal, {
  bool loans = true,
}) {
  final rnd = Random(7);
  final now = DateTime.now().millisecondsSinceEpoch;
  final rows = <Map<String, dynamic>>[];
  var order = 0;
  for (final c in _cats) {
    rows.add(
      _row('cat', c.id, {
        'sortOrder': order++,
        'id': c.id,
        'name': c.name,
        'icon': c.cp,
        'color': c.color,
        'budget': c.type == 'expense' && c.id == 'food' ? 15000 : 0,
        'type': c.type,
      }),
    );
  }
  for (final e in _events) {
    rows.add(
      _row('proj', e[0] as String, {
        'id': e[0],
        'name': e[1],
        'note': '',
        'created': now - 400 * _day,
        'icon': e[3],
        'color': e[2],
      }),
    );
  }
  for (var i = 0; i < entries; i++) {
    final t = _txn(rnd, i, now, 3 * 365 * _day);
    rows.add(_row('txn', t['id'] as String, t));
  }
  // Loans: lent and borrowed, with repayments and top-ups.
  void loan(
    String id,
    String person,
    String kind,
    double lent,
    int ago, {
    List<double> repay = const [],
    List<double> top = const [],
    int remind = 0,
  }) {
    rows.add(
      _row('loan', id, {
        'id': id,
        'person': person,
        'lent': lent,
        'dateLent': now - ago * _day,
        'dueDate': null,
        'note': kind == 'lent' ? 'For rent deposit' : 'Phone EMI',
        'kind': kind,
        'remindAt': remind,
        'ledgerId': 'ledger_personal',
      }),
    );
    for (var k = 0; k < repay.length; k++) {
      rows.add(
        _row('repay', '${id}_r$k', {
          'id': '${id}_r$k',
          'amount': repay[k],
          'date': now - (ago - 10 * (k + 1)) * _day,
          'note': '',
        }, parent: id),
      );
    }
    for (var k = 0; k < top.length; k++) {
      rows.add(
        _row('topup', '${id}_t$k', {
          'id': '${id}_t$k',
          'amount': top[k],
          'date': now - (ago - 5) * _day,
          'note': '',
        }, parent: id),
      );
    }
  }

  if (loans) {
    loan(
      'loan1',
      'Ram Thapa',
      'lent',
      20000,
      60,
      repay: [5000],
      top: [3000],
      remind: now + 3 * _day,
    );
    loan('loan2', 'Sita Karki', 'lent', 8000, 20);
    loan('loan3', 'Hari Basnet', 'lent', 3000, 90, repay: [3000]);
    loan('loan4', 'Maya Gurung', 'borrowed', 15000, 40, repay: [2500]);
  }

  final ledgers = [
    {
      'id': 'ledger_personal',
      'name': 'Personal',
      'icon': '',
      'iconType': 'icon',
      'iconValue': 'personal',
      'sortOrder': 0,
    },
    {
      'id': 'ledger_business',
      'name': 'Business',
      'icon': '',
      'iconType': 'icon',
      'iconValue': 'business',
      'sortOrder': 1,
    },
  ];
  // The phone also sends each account as a 'led' record (the web reads these
  // so a new or edited account shows at once); `accounts` below stays for
  // older pages.
  for (final l in ledgers) {
    rows.add(
      _row('led', l['id'] as String, {
        ...l,
        'isDefault': true,
        'createdAt': 0,
        'icon': 0,
        'budgets': <String, dynamic>{},
      }),
    );
  }
  // The phone's four payment methods (Account records).
  var methodOrder = 0;
  for (final m in const [
    ['acct_cash', 'Cash', 'cash'],
    ['acct_bank', 'Bank', 'bank'],
    ['acct_card', 'Card', 'card'],
    ['acct_ewallet', 'E-wallet', 'wallet'],
  ]) {
    rows.add(
      _row('acct', m[0], {
        'id': m[0],
        'name': m[1],
        'type': m[2],
        'color': 0,
        'sortOrder': methodOrder++,
        'archived': false,
      }),
    );
  }
  final glyphs = <String, dynamic>{
    'categories': {
      for (final c in _cats)
        c.id: c.emoji != null
            ? {'emoji': c.emoji, 'color': c.color}
            : {
                'cp': c.cp,
                if (c.symbol != null) 'symbol': c.symbol,
                'color': c.color,
              },
    },
    'accounts': {
      'ledger_personal': {'cp': 0xf006c}, // person_outline_rounded
      'ledger_business': {'cp': 0xf02c6}, // work_outline_rounded
    },
    'events': {
      for (final e in _events) e[0] as String: {'cp': e[3], 'color': e[2]},
    },
    // renderPaymentIcon per method type (test/lan_adapter_web_settings_test.dart).
    'payment': {
      'cash': 62054,
      'bank': 60978,
      'card': 61327,
      'wallet': 60979,
      'other': 60981,
    },
    'ui': {
      'add': 0xe047,
      'search': 0xe567,
      'close': 0xe16a,
      'delete': 0xe1bb,
      'archive': 61058,
      'merge': 58335,
      'dragHandle': 57862,
      'edit': 0xf00d,
      'back': 0xe092,
      'chevronLeft': 0xe15e,
      'chevronRight': 0xe15f,
      'chevronDown': 0xe353,
      'chevronUp': 0xe356,
      'check': 0xe156,
      'sync': 0xe62f,
      'refresh': 0xe514,
      'visible': 0xf4a1,
      'hidden': 0xf4a0,
      'calendar': 0xf051f,
      'filter': 0xe683,
      'moreVertical': 0xe404,
      'moreHorizontal': 0xe402,
      'income': 0xe67f,
      'expense': 0xe67d,
      'theme': 0xeef9,
      'computer': 0xf151,
      'lock': 0xe3b1,
      'accountAll': '/icons/account_all.svg',
      'sparkle': 0xeea9,
      'restart': 0xe531,
      // The Add drawer's Details rows (lan_store_adapter.dart).
      'time': 0xe556, // schedule
      'merchant': 0xf3ef, // storefront_outlined
      'ledger': 0xee32, // account_balance_outlined
      'event': 0xf02f, // event_outlined
      'note': 0xf231, // notes_outlined
      'nav': {
        'home': '/icons/nav_home.svg',
        'history': '/icons/nav_history.svg',
        'insights': '/icons/nav_insights.svg',
        'ledger': '/icons/nav_ledger.svg',
        'lent': '/icons/nav_lent.svg',
      },
    },
  };
  // The phone's picker lists, written by test/lan_adapter_web_settings_test.dart
  // from the same Dart consts the app uses (run `flutter test` on it once).
  final pickFile = File('.dart_tool/web_dev_pick.json');
  if (pickFile.existsSync()) {
    glyphs['pick'] = jsonDecode(pickFile.readAsStringSync());
  } else {
    stderr.writeln('warning: no .dart_tool/web_dev_pick.json; pickers are empty');
  }
  final settings = <String, dynamic>{
    'userName': 'Binod',
    'currency': 'NPR',
    // WEB_DEV_SYMBOL tries another currency, e.g. ₹ or $.
    'currencySymbol': Platform.environment['WEB_DEV_SYMBOL'] ?? 'रू',
    'calendarSystem': cal,
    'homeLayout': jsonEncode([
      {'id': 'summary', 'span': 12, 'hidden': false},
      {'id': 'pace', 'span': 8, 'hidden': false},
      {'id': 'category', 'span': 4, 'hidden': false},
      {'id': 'recent', 'span': 5, 'hidden': false},
      {'id': 'payment', 'span': 3, 'hidden': false},
      {'id': 'lent', 'span': 4, 'hidden': false},
    ]),
    'accent': {'name': 'Ocean', 'hex': _hex(0xFF28638A), 'onAccent': '#F5F7F6'},
    'themeMode': mode,
    // Customize insights: the phone's whole list in its order (default).
    'insightLayout': jsonEncode([
      for (final (i, id) in const [
        'summary', 'cashFlow', 'whereItWent', 'trend', 'movers', 'rhythm',
        'loans', 'largest', 'howYouPay', 'topNotes', 'topMerchants', 'weekday',
        'incomeSources', 'personalBusiness', 'noSpend', 'recurring',
        'biggestDay', 'loanAgeing', 'events',
      ].indexed)
        {'id': id, 'visible': i <= 7 || id == 'topMerchants'},
    ]),
    // Auto-category rules (first match wins).
    'categoryRules': jsonEncode([
      {'id': 'r1', 'text': 'coffee', 'categoryId': 'coffee', 'type': 'any', 'enabled': true},
      {'id': 'r2', 'text': 'bus', 'categoryId': 'travel', 'type': 'expense', 'enabled': true},
      {'id': 'r3', 'text': 'rent', 'categoryId': 'rent', 'type': 'expense', 'enabled': false},
    ]),
    'accounts': ledgers,
    'avatar': jsonEncode({'type': 'initials'}),
    'glyphs': jsonEncode(glyphs),
  };
  for (final e in settings.entries) {
    rows.add({
      't': 'settings',
      'id': e.key,
      'ua': _ua + 1,
      'device_id': 'dev-phone',
      'd': 0,
      'data': {'value': e.value},
    });
  }
  return rows;
}

/// Keyed store: MemoryLanDataStore removes rows linearly, which is too slow to
/// seed 50000 entries.
class _FakeStore implements LanDataStore {
  bool _seeded = false;
  final Map<String, Map<String, dynamic>> _rows = {};
  @override
  List<Map<String, dynamic>> rows() => _rows.values.toList(growable: false);
  @override
  Iterable<List<Map<String, dynamic>>> rowChunks(int size) sync* {
    final all = rows();
    for (var i = 0; i < all.length; i += size) {
      yield all.sublist(i, i + size > all.length ? all.length : i + size);
    }
  }
  @override
  List<Map<String, dynamic>> rowsFor(List<Map<String, dynamic>> incoming) => [
    for (final r in incoming)
      if (_rows['${r['t']}/${r['id']}'] != null) _rows['${r['t']}/${r['id']}']!,
  ];
  /// WEB_DEV_LOG: one JSON line per row the computer pushed, so a test can
  /// check what reached the "phone" without a UI.
  IOSink? log;

  @override
  Future<void> applyRows(List<Map<String, dynamic>> incoming) async {
    for (final r in incoming) {
      final key = '${r['t']}/${r['id']}';
      if (log != null && _seeded) log!.writeln(jsonEncode(r));
      if (r['d'] == 1) {
        _rows.remove(key);
      } else {
        _rows[key] = Map<String, dynamic>.from(r);
      }
    }
  }
}

Future<Uint8List?> _read(String path) async {
  final f = File(path);
  if (!await f.exists()) return null;
  return f.readAsBytes();
}

String? _flutterFont() {
  final candidates = <String>[];
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) candidates.add(root);
  final exe =
      Platform.resolvedExecutable; // <flutter>/bin/cache/dart-sdk/bin/dart.exe
  final sdk = File(exe).parent.parent.parent.parent.parent.path;
  candidates.add(sdk);
  for (final c in candidates) {
    final p = '$c/bin/cache/artifacts/material_fonts/materialicons-regular.otf';
    if (File(p).existsSync()) return p;
  }
  return null;
}

Future<void> main() async {
  final port = int.tryParse(Platform.environment['WEB_DEV_PORT'] ?? '') ?? 8791;
  final entries =
      int.tryParse(Platform.environment['WEB_DEV_ENTRIES'] ?? '') ?? 2000;
  final tick = int.tryParse(Platform.environment['WEB_DEV_TICK_MS'] ?? '');
  final burst = int.tryParse(Platform.environment['WEB_DEV_BURST'] ?? '') ?? 1;
  final mode = Platform.environment['WEB_DEV_MODE'] ?? 'system';
  final cal = Platform.environment['WEB_DEV_CAL'] ?? 'ad';
  final repo = Directory.current.path;
  final font = _flutterFont();
  if (font == null) stderr.writeln('warning: Material icon font not found');

  final data = _FakeStore();
  final logPath = Platform.environment['WEB_DEV_LOG'];
  if (logPath != null) data.log = File(logPath).openWrite();
  await data.applyRows(
    _seed(
      entries,
      mode,
      cal,
      loans: Platform.environment['WEB_DEV_LOANS'] != '0',
    ),
  );

  data._seeded = true;
  final server = LanServer(
    data: data,
    options: LanServerOptions(
      port: port,
      allowLoopback: true,
      assetLoader: (name) async {
        if (name == 'fonts/MaterialIcons-Regular.otf') {
          return font == null ? null : _read(font);
        }
        if (name.startsWith('assets/icons/')) return _read('$repo/$name');
        if (name.startsWith('webapp/')) {
          final rel = name.substring(7);
          if (rel.contains('..')) return null;
          return _read('$repo/webapp/$rel');
        }
        return null;
      },
    ),
  );
  await server.start();
  var shownCode = '';
  void showCode() {
    final code = server.activeCode ?? server.newCode();
    if (code != shownCode) {
      shownCode = code;
      stdout.writeln('PAIRING CODE $code');
    }
  }

  stdout.writeln('READY ${server.baseUrl} ($entries entries)');
  showCode();

  // Allow tap: approve any code-mode request whose proof is valid.
  final approver = Timer.periodic(const Duration(milliseconds: 300), (_) {
    for (final p in server.pendingApprovals) {
      server.approve('${p['sid']}');
    }
    showCode();
  });

  Timer? ticker;
  if (tick != null) {
    final rnd = Random(99);
    var n = entries;
    ticker = Timer.periodic(Duration(milliseconds: tick), (_) async {
      final changed = <Map<String, dynamic>>[];
      for (var i = 0; i < burst; i++) {
        final t = _txn(rnd, n++, DateTime.now().millisecondsSinceEpoch, _day);
        changed.add(_row('txn', t['id'] as String, t));
      }
      await data.applyRows(changed);
      await server.notifyRowsChanged(changed);
    });
  }

  Timer? flipper;
  final flip = int.tryParse(Platform.environment['WEB_DEV_FLIP_MS'] ?? '');
  if (flip != null) {
    var step = 0;
    flipper = Timer.periodic(Duration(milliseconds: flip), (_) async {
      step++;
      final themes = ['dark', 'light', 'system'];
      final rows = <Map<String, dynamic>>[
        {
          't': 'settings',
          'id': 'themeMode',
          'ua': ++_ua,
          'device_id': 'dev-phone',
          'd': 0,
          'data': {'value': themes[step % 3]},
        },
        {
          't': 'settings',
          'id': 'calendarSystem',
          'ua': ++_ua,
          'device_id': 'dev-phone',
          'd': 0,
          'data': {'value': step.isEven ? 'ad' : 'bs'},
        },
      ];
      await data.applyRows(rows);
      await server.notifyRowsChanged(rows);
      stdout.writeln('FLIP ${themes[step % 3]} ${step.isEven ? 'ad' : 'bs'}');
    });
  }

  await ProcessSignal.sigint.watch().first;
  flipper?.cancel();
  ticker?.cancel();
  approver.cancel();
  await server.stop();
  await data.log?.flush();
  await data.log?.close();
  exit(0);
}
