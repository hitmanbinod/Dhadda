// Inbox -> sorted rows -> entries, and the Auto path. The channel is mocked and
// every message is made up.
import 'package:expense/store.dart';
import 'package:expense/sync/app_notice.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/pay_apps.dart';
import 'package:expense/sync/sms.dart';
import 'package:expense/sync/sms_scan.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pay_apps_support.dart';

bool _all(SmsCandidate _) => true;

final _start = DateTime.now().subtract(const Duration(days: 5));
int _at(int hours) =>
    _start.add(Duration(hours: hours)).millisecondsSinceEpoch;

var _ids = 0;
Map<String, Object?> _sms(int hours, String body, {String sender = 'TestBank'}) =>
    {'id': 'm${_ids++}', 'sender': sender, 'body': body, 'date': _at(hours)};

String _spent(int amount, [String shop = 'DAL BHAT HOUSE']) =>
    'Rs.$amount.00 debited from A/C ending 1234 at $shop.';

const _atm =
    'NPR 2,000.00 withdrawn from ATM, A/C ending 1234. Charge NPR 10.00.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('expense/sms');
  var inbox = <Map<String, Object?>>[];
  final calls = <Map<Object?, Object?>>[];

  setUp(() {
    noPayApps();
    inbox = [];
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          if (call.method != 'readInbox') return true;
          calls.add(call.arguments as Map<Object?, Object?>);
          return inbox;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, null),
  );

  /// [method] answers [value] (or throws it); the rest as usual.
  void answer(String method, Object? value) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          if (call.method == method) {
            if (value is Exception) throw value;
            return value;
          }
          return call.method == 'readInbox' ? inbox : true;
        });
  }

  Future<ExpenseStore> store() async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    return s;
  }

  /// Switched on an hour before the first test message.
  Future<ExpenseStore> autoStore() async {
    final s = await store();
    await s.setSmsMode('auto');
    await s.setSmsAutoSince(_at(-1));
    return s;
  }

  Future<List<String>> addAll(ExpenseStore s) async {
    final built = buildCaptured(s, (await readCaptures(s)).ready);
    await s.saveCaptured(entries: built.entries, records: built.records);
    return [for (final t in built.entries) t.id];
  }

  group('reading', () {
    test('asks for the whole window and skips the old list', () async {
      final s = await store();
      inbox = [_sms(0, _spent(100)), _sms(30, _spent(200))];
      await SmsReader.markImported(['${inbox.first['id']}']);
      final sorted = await readCaptures(s, sinceMs: _at(-1));
      expect(sorted.ready.map((r) => r.candidate.amount), [200]);
      expect(calls.single, {'limit': 3000, 'since': _at(-1)});
    });

    test('more than 100 messages read the same in the background', () async {
      final s = await store();
      inbox = [for (var i = 0; i < 150; i++) _sms(i, _spent(1000 + i))];
      final sorted = await readCaptures(s);
      expect(sorted.ready, hasLength(150));
      expect(sorted.ready.first.candidate.amount, 1000);
    });
  });

  group('building', () {
    test('a payment and money received', () async {
      final s = await store();
      inbox = [
        _sms(0, _spent(1250)),
        _sms(
          30,
          'A/C ending 1234 credited with NPR 500.00 from Sita. '
          'Remarks: lunch share',
        ),
      ];
      final sorted = await readCaptures(s);
      final built = buildCaptured(s, [...sorted.ready, ...sorted.check]);
      final spent = built.entries.first, got = built.entries.last;
      expect(spent.type, 'expense');
      expect(spent.merchant, 'Dal Bhat House');
      expect(spent.date, _at(0));
      expect(spent.mode, 'bank');
      expect(spent.accountId, s.accountIdForModeOrDefault('bank'));
      expect(spent.ledgerId, s.currentLedgerId);
      expect(got.type, 'income');
      expect(got.merchant, isNull);
      expect(got.note, 'From Sita · lunch share');
      expect(built.records.map((r) => r.status), everyElement('added'));
      expect(built.records.map((r) => r.txnId), built.entries.map((t) => t.id));
    });
  });

  group('app payments', () {
    AppNotice notice(int hours, String text) => AppNotice(
      id: 'n$hours',
      package: 'com.f1soft.esewa',
      label: 'eSewa',
      title: 'Send Money',
      text: text,
      dateMs: _at(hours),
    );
    final sent = notice(
      30,
      'You have successfully transferred Rs. 320.0 to Sita.',
    );

    test('read beside the SMS, or alone without the inbox', () async {
      final s = await store();
      await s.setCurrency('NPR');
      inbox = [_sms(0, _spent(100))];
      final both = await readCaptures(s, notices: [sent]);
      expect(both.ready.map((r) => r.candidate.amount), [100, 320]);
      calls.clear();
      final alone = await readCaptures(s, sms: false, notices: [sent]);
      expect(alone.ready.single.candidate.merchant, 'Sita');
      expect(calls, isEmpty);
    });

    test('a category picked in the sheet wins', () async {
      final s = await store();
      await s.setCurrency('NPR');
      final row =
          (await readCaptures(s, sms: false, notices: [sent])).ready.single;
      final built = buildCaptured(
        s,
        [row],
        categories: {row.record.id: 'bills'},
      );
      expect(built.entries.single.categoryId, 'bills');
      expect(built.entries.single.mode, 'ewallet');
    });

    test('an unknown direction makes no entry', () async {
      final s = await store();
      await s.setCurrency('NPR');
      final sorted = await readCaptures(
        s,
        sms: false,
        notices: [
          const AppNotice(
            id: 'u',
            package: 'x.pay',
            label: 'Pay',
            title: 'Info',
            text: 'NPR 40',
            dateMs: 1,
          ),
        ],
      );
      final CaptureRow row = sorted.check.single;
      expect(buildCaptured(s, [row]).entries, isEmpty);
    });
  });

  group('auto, blocked or broken', () {
    test('without permission it reads nothing', () async {
      final s = await autoStore();
      inbox = [_sms(0, _spent(100))];
      s.smsToCheck = 2;
      answer('hasPermission', false);
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      expect(calls, isEmpty);
      expect(s.transactions, isEmpty);
      expect(s.smsToCheck, 2);
    });

    test('a failed read changes nothing and is tried again', () async {
      final s = await autoStore();
      inbox = [_sms(0, _spent(100))];
      s.smsToCheck = 2;
      for (final broken in [null, PlatformException(code: 'SMS')]) {
        answer('readInbox', broken);
        expect(await runAutoCapture(s, trusted: _all), isEmpty);
        expect(s.smsToCheck, 2);
        expect(s.captures, isEmpty);
      }
      answer('hasPermission', true);
      expect(await runAutoCapture(s, trusted: _all), hasLength(1));
    });
  });

  group('app payments waiting on the phone', () {
    const paid = 'You have transferred Rs. 320.0 to Hari Thapa';

    /// The inbox is read only with [allowed].
    List<String> inboxCalls({required bool allowed}) {
      final asked = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
            asked.add(call.method);
            if (call.method == 'readInbox') return inbox;
            return allowed;
          });
      return asked;
    }

    FakePhone phoneWith(int hours) => twoApps()
      ..notice('n1', paid, date: DateTime.fromMillisecondsSinceEpoch(_at(hours)));

    test('Manual counts them and never reads the inbox', () async {
      final s = await store();
      final asked = inboxCalls(allowed: true);
      inbox = [_sms(0, _spent(100))];
      phoneWith(1);
      expect(await captureOnOpen(s), isEmpty);
      expect(s.smsToCheck, 1);
      expect(asked, isEmpty);
      expect(s.transactions, isEmpty);
    });

    test('Auto adds trusted SMS only, and counts the app payment', () async {
      final s = await autoStore();
      inbox = [_sms(0, _spent(100))];
      final notices = await () async {
        phoneWith(1);
        return waitingNotices(s);
      }();
      expect(
        await runAutoCapture(s, trusted: _all, notices: notices),
        hasLength(1),
      );
      expect(s.transactions.single.amount, 100);
      expect(s.smsToCheck, 1);
    });

    test('without SMS access Auto still counts them', () async {
      final s = await autoStore();
      final asked = inboxCalls(allowed: false);
      phoneWith(1);
      expect(await captureOnOpen(s), isEmpty);
      expect(s.smsToCheck, 1);
      expect(asked, ['hasPermission']);
    });

    test('one from before Auto was switched on still waits', () async {
      final s = await autoStore();
      phoneWith(-100);
      await captureOnOpen(s);
      expect(s.smsToCheck, 1);
    });

    test('no access: nothing is read and the count is left', () async {
      final s = await store();
      final phone = phoneWith(1)..allowed = false;
      s.smsToCheck = 4;
      await captureOnOpen(s);
      expect(s.smsToCheck, 4);
      expect(phone.calls, isNot(contains('waiting')));
    });

    test('no payment, a code and already decided are dropped', () async {
      final s = await store();
      final phone = phoneWith(1)
        ..notice('chat', 'Sita sent a photo', date: DateTime.now())
        ..notice(
          'code',
          'Your OTP for payment of Rs 500 is 123456',
          date: DateTime.now(),
        )
        ..notice(
          'failed',
          'Your payment of Rs 500 has failed',
          date: DateTime.now(),
        );
      var notices = await waitingNotices(s);
      // A left-out one stays to be listed.
      expect(notices.map((n) => n.id), ['n1', 'failed']);
      expect(phone.dropped, ['chat', 'code']);

      final sorted = await readCaptures(s, sms: false, notices: notices);
      final built = buildCaptured(s, sorted.ready);
      await s.saveCaptured(entries: built.entries, records: built.records);
      payApps.held.add('n1');
      expect((await waitingNotices(s)).map((n) => n.id), ['n1', 'failed']);
      payApps.held.clear();
      notices = await waitingNotices(s);
      expect(notices.map((n) => n.id), ['failed']);
      expect(phone.dropped, ['chat', 'code', 'n1']);
    });
  });

  group('rescans', () {
    test('left out is offered again, apart from the rest', () async {
      final s = await store();
      inbox = [_sms(0, _atm), _sms(30, _spent(200))];
      final first = await readCaptures(s);
      await s.saveCaptured(
        entries: const [],
        records: [
          for (final r in [...first.ready, ...first.check])
            r.record.copyWith(status: 'skipped'),
          for (final m in first.moved)
            for (final r in m.records) r.copyWith(status: 'moved'),
        ],
      );
      final again = await readCaptures(s);
      expect([...again.ready, ...again.check], isEmpty);
      expect(again.moved, isEmpty);
      expect(again.waiting(true), 0);
      // The payment, and the charge of the move that stays hidden.
      expect(again.skipped.map((r) => r.candidate.amount).toList()..sort(), [
        10,
        200,
      ]);
    });

    test('deleted and edited entries do not return', () async {
      final s = await store();
      inbox = [_sms(0, _spent(100)), _sms(30, _spent(200))];
      final ids = await addAll(s);
      await s.deleteTransaction(ids.first);
      await s.updateTransaction(ids.last, amount: 12345);
      final sorted = await readCaptures(s);
      expect(sorted.ready, isEmpty);
      expect(sorted.check, isEmpty);
    });

    test('a restore on an empty phone doubles nothing', () async {
      final a = await store();
      inbox = [_sms(0, _spent(100)), _sms(30, _spent(200))];
      await addAll(a);
      final raw = a.exportJson();
      final b = await store();
      await b.importSnapshotString(raw, force: true);
      // The phone numbers its messages anew.
      inbox = [for (final m in inbox) {...m, 'id': 'new-${m['id']}'}];
      final sorted = await readCaptures(b);
      expect(sorted.ready, isEmpty);
      expect(sorted.check, isEmpty);
    });
  });

  group('auto', () {
    test('adds trusted rows once, even when run twice at once', () async {
      final s = await autoStore();
      inbox = [_sms(0, _spent(100)), _sms(30, _spent(200))];
      final runs = await Future.wait([
        runAutoCapture(s, trusted: _all),
        runAutoCapture(s, trusted: _all),
      ]);
      expect(runs.expand((e) => e), hasLength(2));
      expect(s.transactions, hasLength(2));
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
    });

    test('nothing is trusted in the app', () async {
      final s = await autoStore();
      inbox = [_sms(0, _spent(100))];
      expect(await runAutoCapture(s), isEmpty);
      expect(s.transactions, isEmpty);
      expect(s.captures, isEmpty);
      expect(s.smsToCheck, 1);
    });

    test('manual mode does nothing', () async {
      final s = await store();
      inbox = [_sms(0, _spent(100))];
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      expect(calls, isEmpty);
    });

    test('switching on adds nothing older', () async {
      final s = await store();
      inbox = [_sms(0, _spent(100))];
      await s.setSmsMode('auto');
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      expect(s.smsToCheck, 0);
      await s.setSmsMode('manual');
      await s.setSmsMode('auto');
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
    });

    test('already on Auto when updating: starts now', () async {
      SharedPreferences.setMockInitialValues({
        'expense_meta_v1': '{"smsMode":"auto"}',
      });
      final s = ExpenseStore();
      await s.load();
      expect((s.smsMode, s.smsAutoSince), ('auto', 0));
      inbox = [_sms(0, _spent(100))];
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      expect(s.smsAutoSince, greaterThan(_at(0)));
    });

    test('undone rows are not added again', () async {
      final s = await autoStore();
      inbox = [_sms(0, _spent(100))];
      final ids = await runAutoCapture(s, trusted: _all);
      await s.undoCaptured(ids);
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      expect(s.transactions, isEmpty);
      expect(s.smsToCheck, 1);
    });

    test('cash is moved and its charge added', () async {
      final s = await autoStore();
      inbox = [_sms(0, _atm)];
      final ids = await runAutoCapture(s, trusted: _all);
      expect(ids, hasLength(1));
      expect(s.transactions.single.amount, 10);
      expect(s.transactions.single.note, 'Bank charge');
      expect(s.transactions.single.categoryId, 'other');
      // Only the charge is remembered; the move is worked out every time.
      expect(s.captures.map((r) => r.status), ['added']);
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      expect(s.transactions, hasLength(1));
    });

    test('an untrusted charge on moved money still waits', () async {
      final s = await autoStore();
      inbox = [_sms(0, _atm)];
      expect(await runAutoCapture(s), isEmpty);
      final sorted = await readCaptures(s);
      expect(sorted.ready.single.candidate.amount, 10);
      expect(await runAutoCapture(s), isEmpty);
      expect(s.smsToCheck, 1);
    });

    test('a scan after an Auto run still lists the move', () async {
      final s = await autoStore();
      inbox = [_sms(0, _atm)];
      await runAutoCapture(s, trusted: _all);
      final sorted = await readCaptures(s);
      expect(sorted.moved, hasLength(1));
      expect(sorted.ready, isEmpty);
    });

    test('the other side arriving after an Auto run pairs', () async {
      final s = await autoStore();
      await s.rememberAccount('9800000001', mine: true);
      inbox = [
        _sms(
          0,
          'NPR 1,000.00 debited from A/C ending 1234. '
          'Fund transfer to 9800000001.',
        ),
      ];
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      inbox = [
        _sms(1, 'You have received NPR 1,000.00 in your wallet.',
            sender: 'eSewa'),
        ...inbox,
      ];
      expect(await runAutoCapture(s, trusted: _all), isEmpty);
      final sorted = await readCaptures(s);
      expect(sorted.moved.single.records, hasLength(2));
      expect(sorted.ready, isEmpty);
      expect(sorted.check, isEmpty);
    });
  });
}
