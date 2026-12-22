// Paying a bill: the payment app, "Did you pay?" and the payment text. The
// app channel, the SMS reader and the clock are fakes; money is only ever
// written by a tap.
import 'package:expense/models.dart';
import 'package:expense/screens/bill_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/bill_pay.dart';
import 'package:expense/sync/pay_apps.dart';
import 'package:expense/sync/sms.dart';
import 'package:expense/widgets/bill_return_watcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

const _details = [
  BillDetail('Counter', 'Baneshwor'),
  BillDetail('SC No.', '023.01.001'),
  BillDetail('Customer ID', '1234567'),
];

/// The phone behind the two channels, and the clock.
class _Phone {
  _Phone(this.tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    const pay = MethodChannel('expense/pay_apps');
    const sms = MethodChannel('expense/sms');
    messenger.setMockMethodCallHandler(pay, (call) async {
      calls.add(call);
      final package = (call.arguments as Map?)?['package'];
      return switch (call.method) {
        'label' => installed[package],
        'list' => [
          for (final e in installed.entries)
            {'package': e.key, 'label': e.value},
        ],
        'open' => opens,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(sms, (call) async {
      smsCalls.add(call.method);
      return switch (call.method) {
        'hasPermission' => smsAllowed,
        'readInbox' => inbox,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(pay, null);
      messenger.setMockMethodCallHandler(sms, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
  }

  final WidgetTester tester;
  final calls = <MethodCall>[];
  final smsCalls = <String>[];
  final installed = <String, String>{PayApps.esewa: 'eSewa'};
  bool opens = true;
  bool smsAllowed = false;
  List<Map<String, Object?>> inbox = [];
  String? clipboard;
  DateTime now = kToday;

  DateTime clock() => now;

  List<String> get methods => [for (final c in calls) c.method];

  Map<String, Object?> text(
    String id,
    Duration after,
    String body, {
    String sender = 'eSewa',
  }) => {
    'id': id,
    'sender': sender,
    'body': body,
    'date': kToday.add(after).millisecondsSinceEpoch,
  };

  /// Leaves the app and comes back [after] later.
  Future<void> leaveAndReturn([
    Duration after = const Duration(minutes: 3),
  ]) async {
    for (final s in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    now = now.add(after);
    for (final s in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
  }
}

Future<String> _electricity(
  WidgetTester tester,
  ExpenseStore store, {
  String payApp = PayApps.esewa,
  bool varies = true,
  List<BillDetail> details = _details,
  String anchor = '2026-12-16',
}) async => (await tester.runAsync(
  () => store.addBill(
    name: 'Electricity',
    amount: 1200,
    categoryId: 'bills',
    anchor: anchor,
    mode: 'bank',
    accountId: 'acct_bank',
    remindDays: -1,
    kind: 'electricity',
    varies: varies,
    details: details,
    payApp: payApp,
  ),
))!;

Widget _app(ExpenseStore store, _Phone phone) => planApp(
  store,
  home: BillReturnWatcher(
    now: phone.clock,
    child: PlanScreen(segment: PlanSegment.bills, now: phone.clock),
  ),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settle(tester);
}

Finder _key(String key) => find.byKey(Key(key));

bool _canSave(WidgetTester tester, String key) =>
    tester.widget<FilledButton>(_key(key)).onPressed != null;

void main() {
  testWidgets('Pay with an app: copies, remembers, notifies, opens', (
    tester,
  ) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    final id = await _electricity(tester, store);
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);

    await _tap(tester, _key('bill-row-pay'));
    expect(phone.clipboard, '1234567');
    expect(
      phone.methods.where((m) => m != 'label'),
      containsAllInOrder(['showDetails', 'open']),
    );
    final shown =
        phone.calls.firstWhere((c) => c.method == 'showDetails').arguments
            as Map;
    expect(shown['title'], 'Electricity bill details');
    expect(shown['lines'], [
      'Counter: Baneshwor',
      'SC No.: 023.01.001',
      'Customer ID: 1234567 (copied)',
    ]);
    expect([for (final c in shown['copies'] as List) (c as Map)['value']], [
      '023.01.001',
      '1234567',
    ]);
    // Nothing is written; the row asks.
    expect(store.transactions, isEmpty);
    expect(BillPay.instance.markerOf(id)?.due, '2026-12-16');
    expect(find.text('Did you pay?'), findsOneWidget);
    expect(find.text('Answer'), findsOneWidget);
    expect(phone.smsCalls, isEmpty);
  });

  testWidgets('back without SMS permission: the plain question', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    final id = await _electricity(tester, store);
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, _key('bill-row-pay'));
    await phone.leaveAndReturn();

    expect(find.text('Did you pay Electricity?'), findsOneWidget);
    // It varies, so no amount is offered and nothing can be saved blind.
    expect(_canSave(tester, 'ask-save'), isFalse);
    expect(find.text('E-wallet'), findsOneWidget);
    await _tap(tester, _key('ask-not-yet'));
    expect(store.transactions, isEmpty);
    expect(BillPay.instance.markerOf(id), isNotNull);

    // Asked again while the payment may still be going on, later not.
    await phone.leaveAndReturn();
    expect(find.text('Did you pay Electricity?'), findsOneWidget);
    await _tap(tester, _key('ask-not-yet'));
    await phone.leaveAndReturn(const Duration(hours: 2));
    expect(find.text('Did you pay Electricity?'), findsNothing);

    await _tap(tester, _key('bill-row-pay'));
    await tester.enterText(_key('amount-input'), '1340');
    await tester.pumpAndSettle();
    await _tap(tester, _key('ask-save'));

    final paid = store.transactions.single;
    expect((paid.amount, paid.billId, paid.billDue), (1340, id, '2026-12-16'));
    expect(paid.effectiveAccountId, 'acct_ewallet');
    expect(store.bills.single.effectiveAccountId, 'acct_bank');
    expect(BillPay.instance.markerOf(id), isNull);
    expect(phone.methods, contains('cancelDetails'));
    expect(find.text('Electricity paid'), findsOneWidget);
    // Permission is never asked for, and nothing is read without it.
    expect(phone.smsCalls, everyElement('hasPermission'));

    await _tap(tester, _key('undo-action'));
    expect(store.transactions, isEmpty);
    expect(BillPay.instance.markerOf(id), isNotNull);
    expect(find.text('Did you pay?'), findsOneWidget);
  });

  testWidgets('a payment text fills the answer and is never imported again', (
    tester,
  ) async {
    final store = await planStore(tester);
    final phone = _Phone(tester)..smsAllowed = true;
    final id = await _electricity(tester, store);
    phone.inbox = [
      phone.text(
        'old',
        const Duration(minutes: -10),
        'Rs 999.00 debited for NEA payment.',
      ),
      phone.text(
        's1',
        const Duration(minutes: 2),
        'Rs 1,340.00 debited for NEA payment.',
      ),
    ];
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, _key('bill-row-pay'));
    await phone.leaveAndReturn();

    expect(find.text('Electricity paid?'), findsOneWidget);
    expect(
      tester.widget<Text>(_key('ask-found-amount')).data,
      contains('1,340'),
    );
    expect(store.transactions, isEmpty);
    await _tap(tester, _key('ask-save'));

    final paid = store.transactions.single;
    expect(paid.amount, 1340);
    expect(paid.date, phone.inbox[1]['date']);
    expect(paid.effectiveAccountId, 'acct_ewallet');
    expect(paid.billId, id);
    expect(await tester.runAsync(SmsReader.importedIds), contains('s1'));
    expect(phone.smsCalls, isNot(contains('ensurePermission')));

    await _tap(tester, _key('undo-action'));
    expect(store.transactions, isEmpty);
    expect(await tester.runAsync(SmsReader.importedIds), isNot(contains('s1')));
  });

  testWidgets('"Not this one" leads to the plain question', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester)..smsAllowed = true;
    final id = await _electricity(tester, store);
    phone.inbox = [
      phone.text('s1', const Duration(minutes: 1), 'Rs 55 debited for topup.'),
    ];
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, _key('bill-row-pay'));
    await phone.leaveAndReturn();

    await _tap(tester, _key('ask-not-this'));
    expect(find.text('Did you pay Electricity?'), findsOneWidget);
    expect(BillPay.instance.markerOf(id)!.rejected, {'s1'});
    expect(store.transactions, isEmpty);
    await _tap(tester, _key('ask-not-yet'));
    await _tap(tester, _key('bill-row-pay'));
    // Not offered a second time.
    expect(find.text('Electricity paid?'), findsNothing);
    expect(find.text('Did you pay Electricity?'), findsOneWidget);
  });

  testWidgets('a question survives the app being killed', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    final id = await _electricity(tester, store, varies: false);
    await tester.runAsync(
      () => BillPay.instance.mark(
        id,
        DateTime(2026, 12, 16),
        kToday,
        PayApps.esewa,
      ),
    );
    phone.now = kToday.add(const Duration(days: 1));
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    expect(find.text('Did you pay Electricity?'), findsOneWidget);
    // A fixed bill's amount is filled in; the day is the day of the tap.
    expect(_canSave(tester, 'ask-save'), isTrue);
    expect(find.text('Dec 15'), findsOneWidget);
    await _tap(tester, _key('ask-not-yet'));

    // Once by itself; after that the bill and its row keep asking.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    expect(find.text('Did you pay Electricity?'), findsNothing);
    expect(find.text('Did you pay?'), findsOneWidget);

    await _tap(tester, find.text('Electricity'));
    expect(find.byType(BillScreen), findsOneWidget);
    await _tap(tester, _key('bill-didnt-pay'));
    expect(_key('bill-question'), findsNothing);
    expect(BillPay.instance.markerOf(id), isNull);
    expect(store.transactions, isEmpty);
  });

  testWidgets('an app that will not open leaves no question', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester)..opens = false;
    final id = await _electricity(tester, store);
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, _key('bill-row-pay'));
    expect(find.text("Couldn't open eSewa."), findsOneWidget);
    expect(BillPay.instance.markerOf(id), isNull);
    expect(phone.methods, contains('cancelDetails'));
    await phone.leaveAndReturn();
    expect(find.text('Did you pay Electricity?'), findsNothing);
  });

  testWidgets('a removed app is said so, on the bill', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester)..installed.clear();
    final id = await _electricity(tester, store);
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, _key('bill-row-pay'));

    expect(find.byType(BillScreen), findsOneWidget);
    expect(find.text('eSewa is not on this phone any more.'), findsOneWidget);
    expect(find.text('Choose a payment app'), findsOneWidget);
    expect(_key('bill-mark-paid'), findsOneWidget);
    expect(BillPay.instance.markerOf(id), isNull);
    expect(phone.methods, isNot(contains('open')));
    expect(phone.clipboard, isNull);
  });

  testWidgets('an app that locks while away asks nothing above the lock', (
    tester,
  ) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    await _electricity(tester, store);
    final locked = ValueNotifier(false);
    addTearDown(locked.dispose);
    await tester.pumpWidget(
      planApp(
        store,
        home: ValueListenableBuilder<bool>(
          valueListenable: locked,
          builder: (_, value, _) => value
              ? const Scaffold(body: Text('PIN'))
              : BillReturnWatcher(
                  now: phone.clock,
                  child: PlanScreen(
                    segment: PlanSegment.bills,
                    now: phone.clock,
                  ),
                ),
        ),
      ),
    );
    await settle(tester);
    await _tap(tester, _key('bill-row-pay'));
    // Locked on the way out, as the shell does; no frame runs while away.
    for (final s in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    locked.value = true;
    for (final s in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(tester);
    expect(find.text('PIN'), findsOneWidget);
    expect(find.text('Did you pay Electricity?'), findsNothing);

    // Asked once unlocked.
    locked.value = false;
    await settle(tester);
    expect(find.text('Did you pay Electricity?'), findsOneWidget);
  });

  testWidgets('automatic import leaves the waiting text alone', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester)..smsAllowed = true;
    final id = await _electricity(tester, store);
    final rows = [
      phone.text('s1', const Duration(minutes: 2), 'Rs 1,340 debited.'),
      phone.text('s2', const Duration(minutes: 9), 'Rs 60 debited.'),
    ];
    Future<Set<String>?> held(DateTime now) => tester.runAsync(
      () => BillPay.instance.heldSmsIds(store, rows, now),
    );
    expect(await held(kToday), isEmpty);
    await tester.runAsync(
      () => BillPay.instance.mark(
        id,
        DateTime(2026, 12, 16),
        kToday,
        PayApps.esewa,
      ),
    );
    expect(await held(kToday.add(const Duration(hours: 1))), {'s1'});
    expect(await held(kToday.add(const Duration(days: 4))), isEmpty);
    await tester.runAsync(
      () => store.payBill(id, DateTime(2026, 12, 16), amount: 1340),
    );
    expect(await held(kToday.add(const Duration(hours: 1))), isEmpty);
  });

  testWidgets('a bill without an app: Pay early says which cycle', (
    tester,
  ) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    final id = await addBill(tester, store, 'Internet', '2027-01-07');
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    // Upcoming rows have no Pay.
    expect(_key('bill-row-pay'), findsNothing);
    await _tap(tester, find.text('Internet'));
    expect(find.text('Pay early'), findsOneWidget);
    expect(_key('bill-pay-with-app'), findsNothing);
    await _tap(tester, _key('bill-pay'));
    expect(find.text('This pays the Jan 7 bill early.'), findsOneWidget);
    await _tap(tester, _key('pay-save'));
    expect(store.transactions.single.billDue, '2027-01-07');
    expect(store.transactions.single.billId, id);
    // The page moves on to the next cycle and lists this one.
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.textContaining('Feb 7'), findsOneWidget);
  });

  testWidgets('bill page: copy, skip, history swipe and deletion', (
    tester,
  ) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    final id = await _electricity(tester, store, payApp: '');
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, find.text('Electricity'));
    expect(find.text('about Rs. 1,200'), findsNothing);
    expect(find.textContaining('about '), findsOneWidget);

    await _tap(tester, _key('bill-copy-2'));
    expect(phone.clipboard, '1234567');
    expect(find.text('Copied Customer ID'), findsOneWidget);

    await _tap(tester, _key('bill-skip'));
    expect(store.bills.single.skips, ['2026-12-16']);
    expect(find.text('Skipped'), findsOneWidget);
    await tester.drag(find.text('Skipped'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await _tap(tester, find.byIcon(Icons.delete_outline).last);
    expect(store.bills.single.skips, isEmpty);

    await tester.runAsync(() => store.deleteBill(id));
    await settle(tester);
    expect(find.byType(BillScreen), findsNothing);
  });

  testWidgets('"Pay with app" saves the choice and opens it', (tester) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    final id = await _electricity(tester, store, payApp: '');
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, find.text('Electricity'));
    await _tap(tester, _key('bill-pay-with-app'));
    // Only what is installed, plus the rest.
    expect(find.text('eSewa'), findsOneWidget);
    expect(find.text('Khalti'), findsNothing);
    expect(find.text('Another app…'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('pay-app-${PayApps.esewa}')));
    expect(store.bills.single.payApp, PayApps.esewa);
    expect(phone.methods, contains('open'));
    expect(BillPay.instance.markerOf(id), isNotNull);
    expect(find.text('Pay with eSewa'), findsOneWidget);
    expect(_key('bill-question'), findsOneWidget);
  });

  testWidgets('a new electricity bill keeps its numbers, repeat and end', (
    tester,
  ) async {
    final store = await planStore(tester);
    final phone = _Phone(tester);
    await tester.pumpWidget(_app(store, phone));
    await settle(tester);
    await _tap(tester, _key('plan-add'));
    await _tap(tester, find.byKey(const ValueKey('bill-kind-electricity')));
    await tester.enterText(
      find.byKey(const ValueKey('bill-detail-Customer ID')),
      '1234567',
    );
    await tester.enterText(_key('amount-input'), '1200');
    await tester.pumpAndSettle();

    await _tap(tester, _key('bill-repeat'));
    await _tap(tester, find.text('Custom…'));
    await tester.enterText(_key('bill-number'), '2');
    await _tap(tester, _key('bill-number-done'));
    await _tap(tester, _key('bill-ends'));
    await _tap(tester, find.text('After a number of payments'));
    await tester.enterText(_key('bill-number'), '3');
    await _tap(tester, _key('bill-number-done'));
    await _tap(tester, _key('bill-save'));

    final bill = store.bills.single;
    expect((bill.name, bill.kind, bill.varies), (
      'Electricity',
      'electricity',
      true,
    ));
    expect((bill.repeat, bill.every, bill.endCount), ('month', 2, 3));
    expect([for (final d in bill.details) (d.label, d.value)], [
      ('Customer ID', '1234567'),
    ]);
  });

  for (final brightness in Brightness.values) {
    testWidgets('bill page targets, labels and contrast ($brightness)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final store = await planStore(tester);
      _Phone(tester);
      final id = await _electricity(tester, store);
      await tester.runAsync(
        () => store.payBill(id, DateTime(2026, 11, 16), amount: 1100),
      );
      await tester.runAsync(
        () => BillPay.instance.mark(
          id,
          DateTime(2026, 12, 16),
          kToday,
          PayApps.esewa,
        ),
      );
      await tester.pumpWidget(
        planApp(
          store,
          brightness: brightness,
          home: BillScreen(billId: id, now: () => kToday),
        ),
      );
      await settle(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('2x text on a 360dp phone: page, chooser and question', (
    tester,
  ) async {
    final store = await planStore(tester, size: const Size(360, 740));
    final phone = _Phone(tester);
    final id = await _electricity(tester, store);
    await tester.pumpWidget(
      planApp(
        store,
        textScale: 2,
        home: BillScreen(billId: id, now: phone.clock),
      ),
    );
    await settle(tester);
    expect(tester.takeException(), isNull);
    await _tap(tester, _key('bill-change-app'));
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byKey(const ValueKey('pay-app-${PayApps.esewa}')));
    await _tap(tester, _key('bill-pay'));
    await _tap(tester, _key('bill-answer'));
    expect(find.text('Did you pay Electricity?'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
