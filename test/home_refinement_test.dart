// Home refinement: bare accent account icon, account-only greeting, fixed
// vertical rhythm, named icon/emoji fields and the Add-account picker.
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/theme/top_bar_tokens.dart';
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
    home: Scaffold(body: HomeScreen(onAdd: () {})),
  ),
);

void main() {
  test('legacy ledgers migrate to named icons without losing data', () {
    final personal = Ledger.fromJson({
      'id': kPersonalLedgerId,
      'name': 'Personal',
      'icon': Icons.person_outline.codePoint,
    });
    expect(migrateLedgerIcon(personal).iconValue, kAccountIconPersonal);

    final business = Ledger.fromJson({
      'id': kBusinessLedgerId,
      'name': 'Business',
      'icon': Icons.work_outline.codePoint,
    });
    expect(migrateLedgerIcon(business).iconValue, kAccountIconBusiness);

    final custom = Ledger.fromJson({
      'id': 'custom',
      'name': 'Trip',
      'icon': Icons.flight.codePoint,
    });
    expect(
      migrateLedgerIcon(custom).iconValue,
      accountIconKeyForCodePoint(Icons.flight.codePoint),
    );
    expect(
      accountIconDataForKey(migrateLedgerIcon(custom).iconValue),
      Icons.flight,
    );

    final emoji = Ledger.fromJson({
      'id': 'custom',
      'name': 'Garden',
      'iconType': kAccountIconTypeEmoji,
      'iconValue': '🌱',
    });
    expect(emoji.iconType, kAccountIconTypeEmoji);
    expect(emoji.iconValue, '🌱');
  });

  test('emoji accounts persist their icon fields', () async {
    final store = await _freshStore();
    await store.load();
    final id = await store.addLedger(
      'Garden',
      iconType: kAccountIconTypeEmoji,
      iconValue: '🌱',
    );
    expect(store.ledgerOf(id).iconType, kAccountIconTypeEmoji);
    expect(store.ledgerOf(id).iconValue, '🌱');

    final reloaded = ExpenseStore(
      domainOverride: PrefsDomainStore(await SharedPreferences.getInstance()),
    );
    await reloaded.load();
    expect(reloaded.ledgerOf(id).iconValue, '🌱');
    expect(reloaded.ledgerOf(id).iconType, kAccountIconTypeEmoji);
  });

  testWidgets('tapping the Home account icon opens the Accounts sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _freshStore();
    await store.load();
    await tester.pumpWidget(_shell(store));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-account-switch')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-all')), findsOneWidget);
    expect(find.text('All Accounts'), findsOneWidget);
    expect(find.byKey(const Key('account-add')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sheet is still reachable after the header collapses', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _freshStore();
    await store.load();
    await tester.pumpWidget(_shell(store));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -240));
    await tester.pumpAndSettle();
    // The expanded icon is faded out; the collapsed trailing copy is live.
    await tester.tap(find.byKey(const Key('home-account-switch-collapsed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-all')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Balance has no Overspent prompt and the rhythm uses tokens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _freshStore();
    await store.load();
    await tester.pumpWidget(_shell(store));
    await tester.pumpAndSettle();

    expect(find.text('Balance'), findsOneWidget);
    expect(find.textContaining('Overspent'), findsNothing);
    expect(find.textContaining(' · '), findsNothing);

    // Top 32 + header 44 + 24 gap + title 48 + 8 below = 156;
    // the Balance label is 16dp below the title row (8 + 8).
    expect(TopBarTokens.headerHeight, Spacing.tapCompact);
    expect(TopBarTokens.headerToTitle, Spacing.xl);
    expect(TopBarTokens.titleLineHeight, 48);
    expect(
      DesignTokens.homeHeaderTop +
          TopBarTokens.headerHeight +
          TopBarTokens.headerToTitle +
          TopBarTokens.titleLineHeight +
          TopBarTokens.titleBottomPaddingExpanded,
      TopBarTokens.expandedHeight,
    );
    expect(TopBarTokens.titleToFirstSection + Spacing.sm, Spacing.lg);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add account supports the Icons/Emoji toggle and preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _freshStore();
    await store.load();

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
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
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-add')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-icon-preview')), findsOneWidget);
    expect(find.byKey(const Key('account-icon-wallet')), findsOneWidget);
    expect(find.byKey(const Key('account-icon-card')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('account-new-name')), 'Garden');
    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-emoji-search')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('account-emoji-search')), 'wallet');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-emoji-💰')), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-emoji-💰')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-new-save')));
    await tester.pumpAndSettle();

    final garden = store.ledgers().firstWhere((l) => l.name == 'Garden');
    expect(garden.iconType, kAccountIconTypeEmoji);
    expect(garden.iconValue, '💰');
    expect(tester.takeException(), isNull);
  });
}
