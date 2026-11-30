// The Home account picker is the same anchored popup card as the 3-dots
// overflow menu, with selection shown only by colour and long-press editing.
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/popup_menu.dart';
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
        home: Scaffold(body: HomeScreen(onAdd: () {})),
      ),
    );

Future<void> _pumpHome(WidgetTester tester, ExpenseStore store) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(_shell(store));
  await tester.pumpAndSettle();
}

Future<void> _openAccounts(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('home-account-switch')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('account popup and 3-dots popup share the same card', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    await _pumpHome(tester, store);

    await tester.tap(find.byKey(const Key('home-more')));
    await tester.pumpAndSettle();
    final overflow =
        tester.renderObject<RenderBox>(find.byType(AppPopupPanel));
    expect(overflow.size.width, greaterThanOrEqualTo(AppPopupPanel.minWidth));
    expect(overflow.size.width, lessThanOrEqualTo(tester.view.physicalSize.width - 32));

    await tester.tapAt(const Offset(8, 500));
    await tester.pumpAndSettle();
    await _openAccounts(tester);
    final accounts =
        tester.renderObject<RenderBox>(find.byType(AppPopupPanel));
    expect(accounts.size.width, greaterThanOrEqualTo(AppPopupPanel.minWidth));
    expect(accounts.size.width, lessThanOrEqualTo(tester.view.physicalSize.width - 32));
    expect(find.byKey(const Key('account-all')), findsOneWidget);
    expect(find.byKey(const Key('account-add')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selection is colour-only: no check and no pencil', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    await store.addLedger('Trip');
    await store.selectAllAccounts();
    await _pumpHome(tester, store);
    await _openAccounts(tester);

    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(
      find.byKey(ValueKey('account-edit-$kPersonalLedgerId')),
      findsNothing,
    );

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
    expect(allLabel.style?.fontWeight, FontWeight.w400);
    // Every row shares one weight so a selection change cannot resize the
    // card; w400 avoids the fake-bold halo, and only the colour marks the
    // selected account.
    expect(personalLabel.style?.fontWeight, FontWeight.w400);
    expect(allLabel.style?.color, isNot(personalLabel.style?.color));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a row selects it and closes the popup', (tester) async {
    final store = await _freshStore();
    await store.load();
    await _pumpHome(tester, store);
    await _openAccounts(tester);

    await tester.tap(find.byKey(ValueKey('account-$kBusinessLedgerId')));
    await tester.pumpAndSettle();

    expect(store.currentLedgerId, kBusinessLedgerId);
    expect(find.byKey(const Key('account-all')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long press opens the edit sheet and All is not editable', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    final id = await store.addLedger('Trip');
    await _pumpHome(tester, store);
    await _openAccounts(tester);

    await tester.longPress(find.byKey(ValueKey('account-$id')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-edit-name')), findsOneWidget);

    // Save (no changes) to close the editor, then confirm All Accounts has
    // no edit gesture.
    await tester.tap(find.byKey(const Key('account-edit-save')));
    await tester.pumpAndSettle();
    await _openAccounts(tester);
    await tester.longPress(find.byKey(const Key('account-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-edit-name')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('header and picker follow the account icon fields', (
    tester,
  ) async {
    final store = await _freshStore();
    await store.load();
    final id = await store.addLedger(
      'Garden',
      iconType: kAccountIconTypeEmoji,
      iconValue: '🌱',
    );
    await store.setCurrentLedger(id);
    await _pumpHome(tester, store);

    // Expanded header + faded collapsed copy both show the same emoji.
    expect(find.text('🌱'), findsNWidgets(2));
    await _openAccounts(tester);
    expect(find.text('🌱'), findsNWidgets(3));

    await tester.longPress(find.byKey(ValueKey('account-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Icons'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-icon-card')));
    await tester.tap(find.byKey(const Key('account-edit-save')));
    await tester.pumpAndSettle();

    expect(store.ledgerOf(id).iconValue, 'card');
    expect(find.text('🌱'), findsNothing);
    expect(find.byIcon(Icons.credit_card), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
