// Accounts are manageable after creation: a visible edit button on every
// switcher row opens the edit sheet, where custom books can also be deleted.
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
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

Widget _shell(ExpenseStore store) => ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              key: const Key('open-sheet'),
              onPressed: () => AccountSwitcherSheet.show(context, store),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

Future<void> _openSwitcher(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open-sheet')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('custom account can be renamed through its visible edit button', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    final id = await store.addLedger('Trip');
    await tester.pumpWidget(_shell(store));
    await _openSwitcher(tester);

    expect(find.byKey(ValueKey('account-edit-$id')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('account-edit-$id')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-edit-name')), findsOneWidget);
    expect(find.byKey(const Key('account-delete')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('account-edit-name')), 'Holiday');
    await tester.tap(find.byKey(const Key('account-edit-save')));
    await tester.pumpAndSettle();

    expect(store.ledgerOf(id).name, 'Holiday');
    // Tapping Edit must not select the book or close the switcher.
    expect(store.currentLedgerId, kPersonalLedgerId);
    expect(find.byKey(ValueKey('account-$id')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('custom account can be deleted after confirmation', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    final id = await store.addLedger('Trip');
    await store.setCurrentLedger(id);
    await tester.pumpWidget(_shell(store));
    await _openSwitcher(tester);

    await tester.tap(find.byKey(ValueKey('account-edit-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-delete')));
    await tester.pumpAndSettle();

    expect(find.text('Delete account?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(store.ledgers().any((l) => l.id == id), isFalse);
    expect(store.currentLedgerId, kPersonalLedgerId);
    expect(find.byKey(ValueKey('account-$id')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('built-in books are editable but never deletable', (tester) async {
    final store = await _freshStore();
    await store.load();
    await tester.pumpWidget(_shell(store));
    await _openSwitcher(tester);

    expect(
      find.byKey(ValueKey('account-edit-$kPersonalLedgerId')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(ValueKey('account-edit-$kPersonalLedgerId')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-edit-name')), findsOneWidget);
    expect(find.byKey(const Key('account-delete')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
