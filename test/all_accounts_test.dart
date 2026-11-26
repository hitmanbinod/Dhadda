// "All accounts" is a genuine selection mode: one persisted flag beside
// currentLedgerId, no synthetic ledger and no duplicated records.
import 'package:expense/analytics.dart';
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/account_mode_icon.dart';
import 'package:expense/widgets/account_switcher_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> _freshStore() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return ExpenseStore(domainOverride: PrefsDomainStore(prefs));
}

Future<ExpenseStore> _reloadStore() async => ExpenseStore(
  domainOverride: PrefsDomainStore(await SharedPreferences.getInstance()),
);

Widget _shell(ExpenseStore store, {Widget? home}) =>
    ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: home ?? Scaffold(body: HomeScreen(onAdd: () {})),
      ),
    );

/// Pushes the sheet as a route so its Navigator.pop() has a destination.
Widget _sheetShell(
  ExpenseStore store, {
  String? selectedId,
  ValueChanged<String>? onPick,
}) => _shell(
  store,
  home: Scaffold(
    body: Builder(
      builder: (context) => ElevatedButton(
        key: const Key('open-sheet'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              body: AccountSwitcherSheet(
                store: store,
                selectedId: selectedId,
                onPick: onPick,
              ),
            ),
          ),
        ),
        child: const Text('open'),
      ),
    ),
  ),
);

void main() {
  test(
    'typed selection persists; currentLedgerId stays a real ledger id',
    () async {
      final store = await _freshStore();
      await store.load();
      expect(
        store.accountSelection,
        AccountSelection.ledger(kPersonalLedgerId),
      );
      expect(store.allAccounts, isFalse);

      final businessId = kBusinessLedgerId;
      expect(await store.setCurrentLedger(businessId), isTrue);
      expect(store.allAccounts, isFalse);
      expect(store.accountSelection, AccountSelection.ledger(businessId));

      await store.selectAllAccounts();
      expect(store.allAccounts, isTrue);
      expect(store.accountSelection, AccountSelection.all);
      expect(store.activeAccountName, 'All Accounts');
      // The last individual book is preserved as the return destination.
      expect(store.currentLedgerId, businessId);

      var reloaded = await _reloadStore();
      await reloaded.load();
      expect(reloaded.allAccounts, isTrue);
      expect(reloaded.accountSelection, AccountSelection.all);
      expect(reloaded.currentLedgerId, businessId);

      final customId = await reloaded.addLedger('Trip');
      expect(await reloaded.setCurrentLedger(customId), isTrue);
      expect(reloaded.allAccounts, isFalse);
      reloaded = await _reloadStore();
      await reloaded.load();
      expect(reloaded.allAccounts, isFalse);
      expect(reloaded.accountSelection, AccountSelection.ledger(customId));
    },
  );

  test(
    'combined view aggregates three books without duplicating records',
    () async {
      final store = await _freshStore();
      await store.load();
      final customId = await store.addLedger(
        'Travel',
        icon: Icons.flight.codePoint,
      );
      final now = DateTime.now();

      Future<void> txn(double amount, String type, String id) =>
          store.addTransaction(
            type: type,
            amount: amount,
            categoryId: 'food',
            date: now,
            ledgerId: id,
          );
      await txn(100, 'expense', kPersonalLedgerId);
      await txn(500, 'income', kPersonalLedgerId);
      await txn(200, 'expense', kBusinessLedgerId);
      await txn(50, 'expense', customId);
      await txn(100, 'income', customId);

      await store.addLoan(
        person: 'P',
        amount: 100,
        date: now,
        ledgerId: kPersonalLedgerId,
      );
      await store.addLoan(
        person: 'B',
        amount: 200,
        date: now,
        ledgerId: kBusinessLedgerId,
      );
      await store.addLoan(
        person: 'C',
        amount: 300,
        date: now,
        ledgerId: customId,
      );
      await store.addBorrow(
        person: 'X',
        amount: 50,
        date: now,
        ledgerId: kBusinessLedgerId,
      );

      // Per-book budgets are edited against the individual book, as before.
      await store.setCurrentLedger(kPersonalLedgerId);
      await store.setBudget('food', 100);
      await store.setCurrentLedger(kBusinessLedgerId);
      await store.setBudget('food', 200);
      await store.setCurrentLedger(customId);
      await store.setBudget('food', 50);

      await store.selectAllAccounts();

      expect(store.transactions, hasLength(5));
      expect(store.ledgerTransactions, hasLength(5));
      expect(store.ledgerTransactions.map((t) => t.id).toSet(), hasLength(5));
      expect(store.ledgerTransactions.map((t) => t.ledgerId).toSet(), {
        kPersonalLedgerId,
        kBusinessLedgerId,
        customId,
      });
      // Every record keeps its original ledger association.
      expect(
        store.transactions.where((t) => t.ledgerId == customId),
        hasLength(2),
      );

      final month = store.monthly(now);
      expect(month.spend, 350);
      expect(month.income, 600);
      expect(month.income - month.spend, 250);
      expect(store.spendByCategory(now)['food'], 350);
      expect(store.insights(InsightPeriod.month).spend, 350);
      expect(store.howYouPay(InsightPeriod.month).total, 350);
      expect(store.monthTxns(now), hasLength(5));
      expect(store.recentTransactions(3), hasLength(3));
      expect(
        store.recentTransactions(3).map((t) => t.id).toSet(),
        hasLength(3),
      );

      expect(store.ledgerLoans, hasLength(4));
      expect(store.pendingLoansTotal, 600);
      expect(store.pendingBorrowedTotal, 50);

      expect(store.budgetFor('food'), 350);
      // An explicit book still scopes the budget, even in the combined view.
      expect(store.budgetFor('food', ledgerId: kBusinessLedgerId), 200);
    },
  );

  test(
    'switching across all four selections changes figures immediately',
    () async {
      final store = await _freshStore();
      await store.load();
      final customId = await store.addLedger('Travel');
      final now = DateTime.now();
      for (final entry in [
        (100.0, kPersonalLedgerId),
        (200.0, kBusinessLedgerId),
        (50.0, customId),
      ]) {
        await store.addTransaction(
          type: 'expense',
          amount: entry.$1,
          categoryId: 'food',
          date: now,
          ledgerId: entry.$2,
        );
      }

      // A fresh install starts on Personal, before any switch.
      expect(store.allAccounts, isFalse);
      expect(store.monthly(now).spend, 100);
      await store.setCurrentLedger(kPersonalLedgerId);
      expect(store.monthly(now).spend, 100);
      await store.setCurrentLedger(kBusinessLedgerId);
      expect(store.monthly(now).spend, 200);
      await store.selectAllAccounts();
      expect(store.monthly(now).spend, 350);
      await store.setCurrentLedger(customId);
      expect(store.monthly(now).spend, 50);
      await store.selectAllAccounts();
      expect(store.monthly(now).spend, 350);
      expect(store.allAccounts, isTrue);
    },
  );

  test(
    'deleting a custom book while All accounts is active stays safe',
    () async {
      final store = await _freshStore();
      await store.load();
      final customId = await store.addLedger('Travel');
      final now = DateTime.now();
      await store.addTransaction(
        type: 'expense',
        amount: 75,
        categoryId: 'food',
        date: now,
        ledgerId: customId,
      );
      await store.selectAllAccounts();
      expect(store.monthly(now).spend, 75);

      expect(await store.deleteLedger(customId), isTrue);
      expect(store.allAccounts, isTrue);
      expect(store.transactions.single.ledgerId, kPersonalLedgerId);
      expect(store.ledgerTransactions, hasLength(1));
      expect(store.monthly(now).spend, 75);
    },
  );

  testWidgets('Home header and greeting follow the four selections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _freshStore();
    await store.load();
    final customId = await store.addLedger(
      'Trip',
      icon: Icons.flight.codePoint,
    );
    await tester.pumpWidget(_shell(store));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-mode-personal')), findsOneWidget);
    expect(find.textContaining('· Personal'), findsNothing);
    expect(find.textContaining('Good '), findsOneWidget);

    await store.setCurrentLedger(kBusinessLedgerId);
    await tester.pump();
    expect(find.byKey(const Key('account-mode-business')), findsOneWidget);
    expect(find.textContaining('· Business'), findsNothing);

    await store.setCurrentLedger(customId);
    await tester.pump();
    expect(find.byIcon(Icons.flight), findsNWidgets(2));
    expect(find.byIcon(Icons.switch_account_outlined), findsNothing);

    await store.selectAllAccounts();
    await tester.pump();
    expect(find.byKey(const Key('account-mode-all')), findsOneWidget);
    expect(find.textContaining('· All accounts'), findsNothing);
    expect(find.byKey(const Key('home-account-switch')), findsOneWidget);
    expect(find.byKey(const Key('home-more')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switcher offers a permanent All accounts row only on Home', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    final customId = await store.addLedger(
      'Trip',
      icon: Icons.flight.codePoint,
    );

    await tester.pumpWidget(_sheetShell(store));
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-all')), findsOneWidget);
    expect(find.text('All Accounts'), findsOneWidget);
    expect(find.byKey(ValueKey('account-$customId')), findsOneWidget);
    expect(find.byIcon(Icons.flight), findsOneWidget);
    expect(find.byKey(const Key('account-add')), findsOneWidget);

    expect(
      find.descendant(
        of: find.byKey(const Key('account-all')),
        matching: find.byIcon(Icons.check),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('account-all')));
    await tester.pumpAndSettle();
    expect(store.allAccounts, isTrue);
    expect(find.byKey(const Key('account-all')), findsNothing); // sheet closed

    // Reopen: the All label is accented and bold; no row carries a tick.
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    final allLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('account-all')),
        matching: find.text('All Accounts'),
      ),
    );
    final personalLabel = tester.widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('account-$kPersonalLedgerId')),
        matching: find.text('Personal'),
      ),
    );
    expect(allLabel.style?.fontWeight, FontWeight.w600);
    expect(personalLabel.style?.fontWeight, FontWeight.w400);
    expect(allLabel.style?.color, isNot(personalLabel.style?.color));
    expect(find.byIcon(Icons.check), findsNothing);

    // Form pick mode still offers real ledger ids only. Tear down the old
    // navigator first so the pushed sheet route cannot survive the swap.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _sheetShell(store, selectedId: kPersonalLedgerId, onPick: (_) {}),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-all')), findsNothing);
    expect(find.byKey(const Key('account-add')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('mode helper maps the typed selection', () {
    expect(accountModeOfSelection(AccountSelection.all), AccountMode.all);
    expect(
      accountModeOfSelection(AccountSelection.ledger(kPersonalLedgerId)),
      AccountMode.personal,
    );
    expect(
      accountModeOfSelection(AccountSelection.ledger(kBusinessLedgerId)),
      AccountMode.business,
    );
    expect(accountModeOfSelection(AccountSelection.ledger('custom')), isNull);
  });
}
