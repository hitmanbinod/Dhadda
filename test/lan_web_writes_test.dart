// Records the computer's web page pushes (webapp/js/pages/manage.js, loans.js,
// accounts.js, history.js bulk actions) must be accepted by the phone exactly
// like any other device's: same shapes, a parent for loan children, positions
// in `sortOrder`, tombstones for deletes.
import 'package:expense/store.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

int _ua = DateTime.now().millisecondsSinceEpoch + 100000;

Map<String, dynamic> _row(String t, String id, Map<String, dynamic> data,
        {int d = 0, String? parent}) =>
    {
      't': t,
      'id': id,
      'ua': ++_ua,
      'device_id': 'web',
      'd': d,
      'data': data,
      'parent': ?parent,
    };

void main() {
  late ExpenseStore store;
  late ExpenseLanDataStore data;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    store.deviceId = 'phone';
    data = ExpenseLanDataStore(store);
  });

  test('category create, re-order and delete from the computer', () async {
    final n = store.categories.length;
    await data.applyRows([
      _row('cat', 'web_cat', {
        'id': 'web_cat', 'name': 'Snacks', 'icon': 0xe532, 'color': 0xFF009688,
        'budget': 0, 'type': 'expense', 'sortOrder': n,
      }),
    ]);
    expect(store.categories.any((c) => c.id == 'web_cat'), isTrue);
    expect(store.categories.last.id, 'other'); // Other stays last

    // Drag Snacks to the front: it and the shifted ones carry new positions.
    final order = [for (final c in store.categories) c.id]
      ..remove('web_cat')
      ..insert(0, 'web_cat');
    await data.applyRows([
      for (var i = 0; i < order.length; i++)
        _row('cat', order[i], {
          ...store.categories.firstWhere((c) => c.id == order[i]).toJson(),
          'sortOrder': i,
        }),
    ]);
    expect(store.categories.first.id, 'web_cat');

    // Delete: entries move to Other, as Store.deleteCategory does.
    await store.addTransaction(
        type: 'expense', amount: 5, categoryId: 'web_cat', date: DateTime.now());
    final t = store.transactions.first;
    await data.applyRows([
      _row('cat', 'web_cat', {}, d: 1),
      _row('txn', t.id, {...t.toJson(), 'categoryId': 'other'}),
    ]);
    expect(store.categories.any((c) => c.id == 'web_cat'), isFalse);
    expect(store.transactions.first.categoryId, 'other');
  });

  test('loan, repayment and top-up records; a bulk edit and an account', () async {
    await data.applyRows([
      _row('loan', 'ln1', {
        'id': 'ln1', 'person': 'Ram', 'kind': 'lent', 'lent': 1000,
        'dateLent': DateTime.now().millisecondsSinceEpoch, 'dueDate': null,
        'note': 'x', 'remindAt': 0, 'ledgerId': 'ledger_personal',
      }),
    ]);
    await data.applyRows([
      _row('repay', 'r1', {'id': 'r1', 'amount': 400, 'date': 1, 'note': ''},
          parent: 'ln1'),
      _row('topup', 't1', {'id': 't1', 'amount': 100, 'date': 2, 'note': ''},
          parent: 'ln1'),
    ]);
    final loan = store.loans.firstWhere((l) => l.id == 'ln1');
    expect(loan.repayments.single.amount, 400);
    expect(loan.topups.single.amount, 100);
    expect(loan.pending, 700);

    await store.addTransaction(
        type: 'expense', amount: 9, categoryId: 'food', date: DateTime.now());
    final tx = store.transactions.first;
    await data.applyRows([
      _row('txn', tx.id, {...tx.toJson(), 'categoryId': 'travel', 'projectId': ''}),
      _row('led', 'led_web', {
        'id': 'led_web', 'name': 'Savings', 'isDefault': false, 'sortOrder': 2,
        'createdAt': 5, 'icon': 0, 'iconType': 'emoji', 'iconValue': '\u{1F3AF}',
        'budgets': <String, dynamic>{},
      }),
    ]);
    expect(store.transactions.first.categoryId, 'travel');
    final led = store.ledgers().firstWhere((l) => l.id == 'led_web');
    expect(led.name, 'Savings');
    expect(led.iconType, 'emoji');
  });

  test('Merge from the computer ends as the phone\'s mergeAccount', () async {
    // Entries on Cash: one with its method set, one old entry without (it
    // counts as the payment's own method), and one on Bank that must stay.
    await store.addTransaction(
        type: 'expense', amount: 10, categoryId: 'food', date: DateTime(2026, 11, 1),
        accountId: 'acct_cash');
    await store.addTransaction(
        type: 'expense', amount: 20, categoryId: 'food', date: DateTime(2026, 11, 2),
        mode: 'cash');
    await store.addTransaction(
        type: 'expense', amount: 30, categoryId: 'food', date: DateTime(2026, 11, 3),
        accountId: 'acct_bank');
    final before = [for (final t in store.transactions) t.toJson()];

    // The phone's own merge, on a copy of the same data.
    SharedPreferences.setMockInitialValues({});
    final phone = ExpenseStore();
    await phone.load();
    phone.deviceId = 'phone';
    await ExpenseLanDataStore(phone).applyRows([
      for (final t in before) _row('txn', t['id'] as String, t),
    ]);
    await phone.mergeAccount('acct_cash', 'acct_bank');

    // What webapp/js/paymethods.js writes: each entry of the merged method
    // with the target's id and payment, and the method saved archived.
    Map<String, dynamic> moved(Map<String, dynamic> t) {
      final onCash = '${t['accountId']}'.isEmpty
          ? t['mode'] == 'cash'
          : t['accountId'] == 'acct_cash';
      return onCash ? {...t, 'accountId': 'acct_bank', 'mode': 'bank'} : t;
    }
    final cash = store.accountOf('acct_cash');
    await data.applyRows([
      for (final t in before)
        if (moved(t)['accountId'] != t['accountId'])
          _row('txn', t['id'] as String, moved(t)),
      _row('acct', 'acct_cash', {...cash.toJson(), 'archived': true}),
    ]);

    expect([for (final t in store.transactions) t.toJson()],
        [for (final t in phone.transactions) t.toJson()]);
    expect(store.accountOf('acct_cash').archived, isTrue);
    expect(store.accountOf('acct_cash').name, phone.accountOf('acct_cash').name);
    expect(store.activeAccounts.map((a) => a.id),
        phone.activeAccounts.map((a) => a.id));
    expect(store.accountEntryCount('acct_cash'), 0);
    expect(store.accountEntryCount('acct_bank'), 3);
  });

  test('payment methods: add, edit, archive, unarchive, reorder, delete', () async {
    // What webapp/js/paymethods.js writes for each action.
    final n = store.accounts.length;
    await data.applyRows([
      _row('acct', 'pm_web', {
        'id': 'pm_web', 'name': 'eSewa', 'type': 'wallet', 'color': 0xFF009688,
        'sortOrder': n, 'archived': false,
      }),
    ]);
    var web = store.accountOf('pm_web');
    expect(web.name, 'eSewa');
    expect(web.type, 'wallet');
    expect(web.color, 0xFF009688);
    expect(store.activeAccounts.last.id, 'pm_web');

    // Edit: name, kind and colour.
    await data.applyRows([
      _row('acct', 'pm_web', {...web.toJson(), 'name': 'Khalti', 'type': 'card', 'color': 0}),
    ]);
    web = store.accountOf('pm_web');
    expect((web.name, web.type, web.color), ('Khalti', 'card', 0));

    // Reorder: drag the new method to the front. Active ones are numbered
    // first, archived ones after them, as Store.reorderAccounts does.
    final order = [for (final a in store.activeAccounts) a.id]
      ..remove('pm_web')
      ..insert(0, 'pm_web');
    await data.applyRows([
      for (var i = 0; i < order.length; i++)
        _row('acct', order[i], {...store.accountOf(order[i]).toJson(), 'sortOrder': i}),
    ]);
    expect([for (final a in store.activeAccounts) a.id], order);

    // Archive, then unarchive.
    await data.applyRows([
      _row('acct', 'pm_web', {...store.accountOf('pm_web').toJson(), 'archived': true}),
    ]);
    expect(store.activeAccounts.any((a) => a.id == 'pm_web'), isFalse);
    expect(store.accountOf('pm_web').archived, isTrue);
    await data.applyRows([
      _row('acct', 'pm_web', {...store.accountOf('pm_web').toJson(), 'archived': false}),
    ]);
    expect(store.activeAccounts.any((a) => a.id == 'pm_web'), isTrue);

    // Delete (no entries): a tombstone, as Store.deleteAccount writes.
    await data.applyRows([_row('acct', 'pm_web', {}, d: 1)]);
    expect(store.accounts.any((a) => a.id == 'pm_web'), isFalse);
    expect(store.activeAccounts.length, n);
  });

  test('a reminder set on the computer reschedules on the phone', () async {
    var changed = 0;
    store.onLoansChanged = () => changed++;
    final when = DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch;
    Map<String, dynamic> loan(int remindAt) => {
          'id': 'ln9', 'person': 'Sita', 'kind': 'lent', 'lent': 500,
          'dateLent': 1000, 'dueDate': null, 'note': '', 'remindAt': remindAt,
          'ledgerId': 'ledger_personal',
        };
    await data.applyRows([_row('loan', 'ln9', loan(0))]);
    final afterAdd = changed;
    expect(afterAdd, greaterThan(0));

    // Change on the computer: the phone's loan hook fires (it rebuilds every
    // OS reminder from the store, Reminders.refresh) and remindAt matches what
    // the phone's own setReminderAt writes.
    await data.applyRows([_row('loan', 'ln9', loan(when))]);
    expect(changed, greaterThan(afterAdd));
    expect(store.loans.single.remindAt, when);

    final afterSet = changed;
    await data.applyRows([_row('loan', 'ln9', loan(0))]);
    expect(changed, greaterThan(afterSet));
    expect(store.loans.single.remindAt, 0);

    // The same loan changed on the phone itself ends in the same state.
    await store.setReminderAt('ln9', DateTime.fromMillisecondsSinceEpoch(when));
    expect(store.loans.single.remindAt, when);
    expect(store.loans.single.person, 'Sita');
    expect(store.loans.single.lent, 500);
  });

  test('an entry from the Add drawer keeps merchant, time, account and event', () async {
    // What webapp/js/drawer.js writes: a trimmed merchant, the day plus the
    // picked hour and minute, the chosen ledger and event.
    final when = DateTime(2026, 12, 10, 20, 40).millisecondsSinceEpoch;
    await data.applyRows([
      _row('proj', 'ev_web', {
        'id': 'ev_web', 'name': 'Trip', 'note': '', 'created': 1, 'icon': 0, 'color': 0xFF009688,
      }),
      _row('txn', 'tx_web', {
        'id': 'tx_web', 'type': 'expense', 'amount': 120.0, 'categoryId': 'other',
        'date': when, 'note': 'lunch', 'mode': 'cash', 'accountId': '',
        'projectId': 'ev_web', 'ledgerId': 'ledger_business', 'merchant': '  Bhat-Bhateni ',
      }),
    ]);
    final t = store.transactions.firstWhere((x) => x.id == 'tx_web');
    expect(t.merchant, 'Bhat-Bhateni');
    expect(t.dateTime, DateTime(2026, 12, 10, 20, 40));
    expect(t.ledgerId, 'ledger_business');
    expect(t.projectId, 'ev_web');
  });
}
