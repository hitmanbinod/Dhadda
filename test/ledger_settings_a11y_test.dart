import 'package:expense/models.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/screens/accounts_screen.dart';
import 'package:expense/screens/category_rules_screen.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/screens/quick_split_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/screens/use_on_computer_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_host.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accessibility of release 3: 48dp targets, a name on every tappable control
/// and readable text in both themes, and no overflow at 2.0x text, on Settings,
/// the Ledger's three segments, Group detail, Add loan, Split bill, Payment
/// methods, Rules and Link to PC.
void main() {
  late ExpenseStore store;
  late String groupId;
  late LinkEngine engine;
  late LanHostController host;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    groupId = await store.addGroup('Trip', memberNames: ['Ana', 'Bikash']);
    final ids = store.groups
        .firstWhere((g) => g.id == groupId)
        .members
        .map((m) => m.id)
        .toList();
    await store.addGroupExpense(
      groupId: groupId,
      title: 'Dinner',
      total: 3000,
      paidByMemberId: ids.first,
      splitMethod: kSplitEqual,
      shares: [
        for (final e in splitEqually(3000, ids, ids.first).entries)
          GroupShare(id: '', memberId: e.key, amount: e.value),
      ],
      date: DateTime(2026, 12, 3),
    );
    await store.addLoan(person: 'Ram', amount: 1000, date: DateTime.now());
    engine = LinkEngine(store);
    host = LanHostController();
  });

  tearDown(() {
    engine.stop();
    host.dispose();
  });

  /// Surface name -> (screen, optional step to run once it is up).
  Map<String, (Widget Function(), Future<void> Function(WidgetTester)?)>
  surfaces() => {
    'Settings': (() => SettingsScreen(engine: engine), null),
    'Ledger loans': (() => const LentScreen(), null),
    'Ledger groups': (
      () => const LentScreen(),
      (t) => _segment(t, 1),
    ),
    'Ledger events': (
      () => const LentScreen(),
      (t) => _segment(t, 2),
    ),
    'Group detail': (
      () => GroupDetailScreen(store: store, groupId: groupId),
      null,
    ),
    'Add loan': (() => AddLoanScreen(store: store), null),
    'Split bill': (() => SplitBillScreen(store: store, groupId: groupId), null),
    'Split a bill': (
      () => QuickSplitScreen(store: store),
      (t) async {
        await t.enterText(find.byType(TextField).first, '1200');
        for (final name in ['Anish', 'Bina']) {
          await t.enterText(find.byKey(const Key('group-member-input')), name);
          await t.testTextInput.receiveAction(TextInputAction.done);
          await t.pumpAndSettle();
        }
      },
    ),
    'Payment methods': (() => const AccountsScreen(), null),
    'Rules': (() => const CategoryRulesScreen(), null),
    'Link to PC': (() => UseOnComputerScreen(host: host), null),
  };

  Future<void> pump(
    WidgetTester tester,
    String name,
    Brightness brightness, {
    double textScale = 1,
  }) async {
    final (build, step) = surfaces()[name]!;
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final screen = build();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: app!,
          ),
          home: screen is LentScreen
              ? Scaffold(body: SafeArea(child: screen))
              : screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (step != null) await step(tester);
  }

  final names = [
    'Settings',
    'Ledger loans',
    'Ledger groups',
    'Ledger events',
    'Group detail',
    'Add loan',
    'Split bill',
    'Split a bill',
    'Payment methods',
    'Rules',
    'Link to PC',
  ];

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final name in names) {
      testWidgets('$name meets the guidelines (${brightness.name})', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pump(tester, name, brightness);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  }

  for (final name in names) {
    testWidgets('$name has no overflow at 2.0x text', (tester) async {
      await pump(tester, name, Brightness.light, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _segment(WidgetTester tester, int index) async {
  tester.widget<SegmentedTabs>(find.byType(SegmentedTabs).first).onChanged(index);
  await tester.pumpAndSettle();
}
