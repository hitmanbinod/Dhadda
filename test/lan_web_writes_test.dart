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
}
