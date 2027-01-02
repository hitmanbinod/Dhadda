// The jobs behind "Ask right away". Every channel is mocked and every message
// is made up.
import 'dart:convert';
import 'dart:io';

import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/payment_ask.dart';
import 'package:expense/sync/sms.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ask_support.dart';
import 'pay_apps_support.dart';

bool _all(SmsCandidate _) => true;

final _start = DateTime.now().subtract(const Duration(hours: 5));
int _at(int minutes) =>
    _start.add(Duration(minutes: minutes)).millisecondsSinceEpoch;

var _ids = 0;
Map<String, Object?> _sms(int minutes, String body) => {
  'id': 'm${_ids++}',
  'sender': 'TestBank',
  'body': body,
  'date': _at(minutes),
};

String _spent(int amount, [String shop = 'HARI THAPA']) =>
    'Rs.$amount.00 debited from A/C ending 1234 at $shop.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('expense/sms');
  var inbox = <Map<String, Object?>>[];
  late FakeAsk phone;

  setUp(() {
    noPayApps();
    inbox = [];
    phone = FakeAsk(on: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          return call.method == 'readInbox' ? inbox : true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, null);
    FakeAsk.remove();
  });

  Future<ExpenseStore> store({bool auto = false}) async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    if (auto) {
      await s.setSmsMode('auto');
      await s.setSmsAutoSince(_at(-60));
    }
    return s;
  }

  Future<Object?> run(ExpenseStore s, Map<String, dynamic> job) =>
      // Through JSON, as the phone passes it.
      runAskJob(
        s,
        jsonDecode(jsonEncode(job)) as Map<String, dynamic>,
        trusted: _all,
      );

  Future<void> arrive(ExpenseStore s, int minutes) =>
      run(s, {'do': 'arrived', 'date': _at(minutes)});

  /// A button of the only notification.
  Future<void> press(ExpenseStore s, String label) =>
      run(s, FakeAsk.job(phone.only, label));

  /// A job of the sheet, for the only notification.
  Future<Object?> sheet(ExpenseStore s, Map<String, dynamic> job) {
    final ref = jsonDecode(phone.only['tap']! as String) as Map;
    return run(s, {...ref.cast<String, dynamic>(), ...job});
  }

  Map<String, String> statuses(ExpenseStore s) => {
    for (final r in s.captures) r.id: r.status,
  };

  group('arrived', () {
    test('Manual asks and saves nothing', () async {
      final s = await store();
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      expect(s.transactions, isEmpty);
      final n = phone.only;
      expect(n['title'], 'Spent रू 400');
      expect(n['text'], 'Hari Thapa · What was this for?');
      expect(n['big'], 'Hari Thapa\nWhat was this for?');
      expect(n['publicTitle'], 'New payment');
      expect(n['asks'], isTrue);
      expect(n['silent'], isFalse);
      final labels = FakeAsk.labels(n);
      expect(labels, hasLength(3));
      expect(labels.last, 'More');
      expect(labels.take(2).toSet(), hasLength(2));
      expect(labels, isNot(contains('Other')));
      // No job carries what the message said.
      expect(jsonEncode(n['actions']), isNot(contains('Hari')));
      expect(n['tap'], isNot(contains('400')));
    });

    test('Auto adds a clear one and only tells', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, _spent(400, 'CITY PHARMACY'))];
      await arrive(s, 0);
      expect(s.transactions.single.categoryId, 'health');
      final n = phone.only;
      expect(n['title'], 'Spent रू 400');
      expect(n['text'], 'Health · City Pharmacy');
      expect(n['asks'], isFalse);
      expect(FakeAsk.labels(n), ['Change']);
    });

    test('Auto adds an unsure one under Other and still asks, once', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      expect(s.transactions.single.categoryId, 'other');
      expect(phone.only['asks'], isTrue);
      phone.calls.clear();
      await arrive(s, 0);
      expect(s.transactions, hasLength(1));
      expect(phone.calls, isNot(contains('show')));
      // Its question stays: Other was not an answer.
      expect(phone.showing, hasLength(1));
    });

    test('a sender Auto does not trust is only asked about', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, _spent(400))];
      await runAskJob(s, {'do': 'arrived', 'date': _at(0)});
      expect(s.transactions, isEmpty);
      expect(phone.only['asks'], isTrue);
    });

    test('a charge is added with its payment', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, '${_spent(400)} Charge NPR 10.00.')];
      await arrive(s, 0);
      expect(s.transactions.map((t) => t.amount).toSet(), {400, 10});
      expect(phone.showing, hasLength(1));
    });

    test('the SMS of a payment an app told takes the question over', () async {
      final s = await store();
      final app = twoApps()
        ..notice(
          'n1',
          'You have transferred Rs. 400.0 to Hari Thapa',
          date: DateTime.fromMillisecondsSinceEpoch(_at(0)),
        );
      await arrive(s, 0);
      final first = phone.showing.keys.single;
      inbox = [_sms(1, _spent(400))];
      await arrive(s, 1);
      expect(phone.showing.keys.single, isNot(first));
      phone.calls.clear();
      await arrive(s, 0);
      expect(phone.calls, isNot(contains('show')));
      expect(app.left, ['n1']);
    });
  });

  group('answering', () {
    test('saves, says so, and Undo asks again', () async {
      final s = await store();
      inbox = [_sms(0, '${_spent(400)} Charge NPR 10.00.')];
      await arrive(s, 0);
      await sheet(s, {'do': 'answer', 'cat': 'shopping'});
      expect(s.transactions.map((t) => t.categoryId).toSet(), {
        'shopping',
        'other',
      });
      final saved = phone.only;
      expect(saved['title'], 'Saved to Shopping');
      expect(saved['text'], 'रू 400 · Hari Thapa');
      expect(saved['silent'], isTrue);
      expect(saved['timeoutMs'], 30000);
      // The phone's side remembers the payment for longer than that.
      final worker = File(
        'android/app/src/main/kotlin/com/dhadda/expense/AskWorker.kt',
      ).readAsStringSync();
      final linger = RegExp(r'LINGER_MS = ([\d_]+)L').firstMatch(worker)![1]!;
      expect(
        int.parse(linger.replaceAll('_', '')),
        greaterThan(saved['timeoutMs']! as int),
      );
      expect(FakeAsk.labels(saved), ['Undo']);

      final undo = FakeAsk.job(saved, 'Undo');
      await run(s, undo);
      expect(s.transactions, isEmpty);
      expect(statuses(s).values, everyElement('held'));
      expect(phone.only['asks'], isTrue);
      expect(phone.only['silent'], isTrue);
      // Twice is the same as once.
      await run(s, undo);
      expect(s.transactions, isEmpty);
    });

    test('the same answer twice adds once', () async {
      final s = await store();
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      final job = FakeAsk.job(phone.only, FakeAsk.labels(phone.only).first);
      await run(s, job);
      await run(s, job);
      expect(s.transactions, hasLength(1));
      // Undo still takes the entry away.
      await press(s, 'Undo');
      expect(s.transactions, isEmpty);
    });

    test('changes an entry Auto made, and Undo changes it back', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, _spent(400, 'CITY PHARMACY'))];
      await arrive(s, 0);
      await sheet(s, {'do': 'answer', 'cat': 'bills'});
      expect(s.transactions.single.categoryId, 'bills');
      await press(s, 'Undo');
      expect(s.transactions.single.categoryId, 'health');
      expect(phone.only['asks'], isFalse);
      expect(phone.only['silent'], isTrue);
      // The category it already has changes nothing.
      final before = s.updatedAt;
      await sheet(s, {'do': 'answer', 'cat': 'health'});
      expect(s.updatedAt, before);
      expect(phone.only['title'], 'Saved to Health');
    });

    test('an app payment keeps its words for Undo', () async {
      final s = await store();
      final app = twoApps()
        ..notice(
          'n1',
          'You have transferred Rs. 400.0 to Hari Thapa',
          date: DateTime.fromMillisecondsSinceEpoch(_at(0)),
        );
      await arrive(s, 0);
      await sheet(s, {'do': 'answer', 'cat': 'shopping'});
      expect(s.transactions.single.categoryId, 'shopping');
      await press(s, 'Undo');
      expect(s.transactions, isEmpty);
      expect(app.left, ['n1']);
      expect(phone.only['asks'], isTrue);
    });

    test('a payment that is gone takes its notification with it', () async {
      final s = await store();
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      inbox = [];
      await sheet(s, {'do': 'answer', 'cat': 'shopping'});
      expect(s.transactions, isEmpty);
      expect(phone.showing, isEmpty);
    });

    test('a new category is made once and used', () async {
      final s = await store();
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      final ref = jsonDecode(phone.only['tap']! as String) as Map;
      final job = {
        ...ref.cast<String, dynamic>(),
        'do': 'newCategory',
        'name': 'Pets',
        'icon': null,
        'color': null,
        'emoji': '🐶',
      };
      await run(s, job);
      await run(s, job);
      final pets = s.categories.where((c) => c.name == 'Pets').single;
      expect(s.transactions.single.categoryId, pets.id);
      expect(s.categoryEmoji[pets.id], '🐶');
    });
  });

  group('not an expense, or moved', () {
    for (final (job, status, title) in [
      ('moved', 'moved', 'Not counted as spending'),
      ('skip', 'skipped', 'Not added'),
    ]) {
      test('$job before it is saved, then Undo', () async {
        final s = await store();
        inbox = [_sms(0, _spent(400))];
        await arrive(s, 0);
        await sheet(s, {'do': job});
        expect(s.transactions, isEmpty);
        expect(statuses(s).values, [status]);
        expect(phone.only['title'], title);
        expect(phone.only['text'], 'रू 400 · Hari Thapa');
        await press(s, 'Undo');
        expect(statuses(s).values, ['held']);
        expect(phone.only['asks'], isTrue);
      });

      test('$job after Auto added it, then Undo', () async {
        final s = await store(auto: true);
        inbox = [_sms(0, _spent(400))];
        await arrive(s, 0);
        await sheet(s, {'do': job});
        expect(s.transactions, isEmpty);
        expect(statuses(s).values, [status]);
        final undo = FakeAsk.job(phone.only, 'Undo');
        await run(s, undo);
        expect(statuses(s).values, ['held']);
        expect(phone.only['asks'], isTrue);
      });
    }

    test('a moved payment leaves its charge to be checked', () async {
      final s = await store();
      inbox = [_sms(0, '${_spent(400)} Charge NPR 10.00.')];
      await arrive(s, 0);
      final key = phone.showing.keys.single;
      await sheet(s, {'do': 'moved'});
      expect(statuses(s), {key: 'moved', chargeId(key): 'held'});
    });

    test('a split entry is left alone', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      final entry = s.transactions.single;
      expect(
        await s.splitTransaction(entry.id, const [SplitPart('Sita', 100)]),
        isTrue,
      );
      await sheet(s, {'do': 'skip'});
      expect(s.transactions, hasLength(1));
    });
  });

  group('what is shown', () {
    test('hidden balances show no amount anywhere', () async {
      final s = await store();
      await s.setHideBalance(true);
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      expect(phone.only['title'], 'Payment made');
      final described = await sheet(s, {'do': 'describe'}) as Map;
      expect(described['subtitle'], 'Payment made · Hari Thapa');
      await sheet(s, {'do': 'answer', 'cat': 'shopping'});
      expect(phone.only['text'], 'Hari Thapa');
    });

    test('suggests what similar payments got, then the most used', () async {
      final s = await store();
      Future<void> entry(String category, {String? merchant, int n = 1}) async {
        for (var i = 0; i < n; i++) {
          await s.addTransaction(
            type: 'expense',
            amount: 10,
            categoryId: category,
            date: DateTime.now().subtract(Duration(days: 20 + i)),
            merchant: merchant,
          );
        }
      }

      await entry('rent', merchant: 'Hari Thapa');
      await entry('fuel', n: 4);
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      expect(FakeAsk.labels(phone.only), ['Rent', 'Fuel', 'More']);
    });

    test('describe gives the sheet what it needs', () async {
      final s = await store();
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      final described = await sheet(s, {'do': 'describe'}) as Map;
      expect(described['subtitle'], 'Spent रू 400 · Hari Thapa');
      expect(described['income'], isFalse);
      expect(described['selected'], isNull);
      expect(
        (described['categories'] as List).length,
        s.categoriesOf('expense').length,
      );
      expect((described['theme'] as Map)['mode'], s.themeMode);
    });

    test('answered in the app, the question goes', () async {
      final s = await store(auto: true);
      inbox = [_sms(0, _spent(400))];
      await arrive(s, 0);
      await cancelDecidedAsks(s);
      expect(phone.showing, hasLength(1));
      await s.updateTransaction(s.transactions.single.id, categoryId: 'rent');
      await cancelDecidedAsks(s);
      expect(phone.showing, isEmpty);
    });
  });
}
