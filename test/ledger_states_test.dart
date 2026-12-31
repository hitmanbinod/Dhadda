// Ledger's empty states, header and the open loan: "All settled" when the
// filter hides settled loans, "No matches" with a way back, "New event", the
// QR header action and the open loan's rows and pills.
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/loan_row.dart';
import 'package:expense/widgets/tonal_pill_button.dart';
import 'package:expense/widgets/top_bar_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Future<void> pump(
    WidgetTester tester,
    ExpenseStore store, {
    VoidCallback? onOpenQrCards,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: LentScreen(onOpenQrCards: onOpenQrCards)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('QR cards is a header action, not a one-item menu', (
    tester,
  ) async {
    final store = await freshStore();
    var opened = 0;
    await pump(tester, store, onOpenQrCards: () => opened++);
    expect(find.byKey(const Key('ledger-more')), findsNothing);
    final qr = find.byKey(const Key('ledger-qr-cards'));
    expect(tester.widget(qr), isA<TopBarAction>());
    expect(find.byTooltip('QR cards'), findsOneWidget);
    await tester.tap(qr);
    expect(opened, 1);
  });

  testWidgets('every loan settled: All settled with Show all', (tester) async {
    final store = await freshStore();
    await store.addLoan(person: 'Ana', amount: 500, date: DateTime.now());
    await store.addRepayment(
      store.loans.single.id,
      500,
      DateTime.now(),
      '',
    );
    await pump(tester, store);

    expect(find.text('All settled'), findsOneWidget);
    expect(find.text('Nothing to receive or pay back.'), findsOneWidget);
    expect(find.text('No loans yet'), findsNothing);
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('All settled'), findsNothing);
  });

  testWidgets('a type filter that hides every loan: No matches, Clear filters', (
    tester,
  ) async {
    final store = await freshStore();
    await store.addLoan(person: 'Ana', amount: 500, date: DateTime.now());
    await pump(tester, store);
    expect(find.text('Ana'), findsOneWidget);

    // Nothing to pay back: the borrowed total filters the list to nothing.
    await tester.tap(find.byKey(const Key('ledger-summary-borrowed')));
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    expect(find.text('Try another filter.'), findsOneWidget);
    expect(find.text('All settled'), findsNothing);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('No matches'), findsNothing);
  });

  testWidgets('no loans at all keeps the first-use state', (tester) async {
    final store = await freshStore();
    await pump(tester, store);
    expect(find.text('No loans yet'), findsOneWidget);
    expect(find.text('Add loan'), findsOneWidget);
  });

  testWidgets('groups hidden by the filter: No matches, Clear filters', (
    tester,
  ) async {
    final store = await freshStore();
    // A group with no expenses is "new", and counts as active, so settle it
    // by filtering on the other status instead.
    await store.addGroup('Trip', memberNames: ['Ana']);
    await pump(tester, store);
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-filter-settled')));
    await tester.pumpAndSettle();

    expect(find.text('No matches'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);
  });

  testWidgets('Events empty offers New event', (tester) async {
    final store = await freshStore();
    await pump(tester, store);
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(find.text('No events yet'), findsOneWidget);
    await tester.tap(find.text('New event'));
    await tester.pumpAndSettle();
    // The shared New event sheet opens.
    expect(find.text('Event name'), findsWidgets);
  });

  testWidgets('open loan: history rows and equal pills', (tester) async {
    final store = await freshStore();
    final day = DateTime(2026, 11, 20);
    await store.addLoan(
      person: 'Ana',
      amount: 1000,
      date: day,
      note: 'Rent',
    );
    final id = store.loans.single.id;
    await store.addRepayment(id, 300, day, 'First part');
    await store.lendMore(id, 200, day, '');
    await pump(tester, store);

    expect(find.byType(LoanLogRow), findsNothing);
    await tester.tap(find.byKey(Key('loan-header-$id')));
    await tester.pumpAndSettle();

    // Lent, the repayment, the top-up, Edit and the reminder.
    expect(find.byType(LoanLogRow), findsNWidgets(5));
    expect(find.text('Reminder'), findsOneWidget);
    expect(find.text('Lent'), findsOneWidget);
    expect(find.text('Repayment'), findsWidgets);
    expect(find.text('Top-up'), findsOneWidget);
    expect(find.textContaining('First part'), findsOneWidget);
    expect(find.textContaining(' - '), findsNothing);
    expect(find.byKey(Key('loan-topup-$id')), findsOneWidget);
    expect(find.text('Lend more'), findsOneWidget);
    expect(find.byKey(Key('loan-repayment-$id')), findsOneWidget);
    final pills = find.byType(TonalPillButton);
    expect(pills, findsNWidgets(2));
    expect(
      tester.getSize(pills.at(0)).width,
      tester.getSize(pills.at(1)).width,
    );
    final bin = tester.getSize(find.byKey(Key('loan-delete-$id')));
    expect(bin.width, greaterThanOrEqualTo(48));
    expect(bin.height, greaterThanOrEqualTo(48));
  });

  testWidgets('a loan opens and closes with animations turned off', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    final store = await freshStore();
    await store.addLoan(person: 'Ana', amount: 500, date: DateTime.now());
    final header = find.byKey(Key('loan-header-${store.loans.single.id}'));
    await pump(tester, store);

    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(LoanLogRow), findsNWidgets(3));
    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(LoanLogRow), findsNothing);
  });

  testWidgets('a settled loan has no Repayment pill', (tester) async {
    final store = await freshStore();
    await store.addLoan(person: 'Ana', amount: 500, date: DateTime.now());
    final id = store.loans.single.id;
    await store.addRepayment(id, 500, DateTime.now(), '');
    await pump(tester, store);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('loan-header-$id')));
    await tester.pumpAndSettle();

    expect(find.text('Lend more'), findsOneWidget);
    expect(find.byKey(Key('loan-repayment-$id')), findsNothing);
    expect(find.byType(TonalPillButton), findsOneWidget);
  });
}
