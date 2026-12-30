// History, Insights and Ledger in every theme: dark, light and pure black,
// at normal and large text, without an overflow or an error.
import 'package:expense/screens/history_screen.dart';
import 'package:expense/groups.dart';
import 'package:expense/home_layout.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/looks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'looks_support.dart';

void main() {
  setUpAll(loadAppFonts);

  /// The Ledger with loans, groups and events, opened on [section].
  Future<ExpenseStore> ledgerStore(WidgetTester tester) async {
    final store = await sampleStore(tester);
    await tester.runAsync(() async {
      final now = DateTime.now();
      DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);
      store.loans = [];
      await store.addBorrow(person: 'Suman', amount: 500, date: ago(10));
      await store.addLoan(person: 'Maya', amount: 400, date: ago(18));
      await store.addLoan(person: 'Ravi', amount: 1500, date: ago(57));
      final ravi = store.loans.singleWhere((l) => l.person == 'Ravi').id;
      await store.addRepayment(ravi, 700, ago(28), 'cash');
      await store.setReminderAt(ravi, DateTime(now.year + 1, 1, 3, 9));
      await store.addGroup('Lunch club', memberNames: ['Asha', 'Dipa']);
      await store.addGroup(
        'Pokhara crew',
        memberNames: ['Asha', 'Suman', 'Kiran', 'Bina'],
        kind: 'trip',
      );
      final flat = await store.addGroup(
        'Flat 4B',
        memberNames: ['Ravi', 'Maya'],
        kind: 'home',
      );
      final members = store.groups.singleWhere((g) => g.id == flat).members;
      await store.addGroupExpense(
        groupId: flat,
        title: 'Gas',
        total: 960,
        paidByMemberId: kYouMemberId,
        splitMethod: 'equal',
        shares: [
          for (final m in members) GroupShare(id: m.id, memberId: m.id, amount: 320),
        ],
      );
    });
    return store;
  }

  LentScreen ledger() => LentScreen(onOpenQrCards: () {});

  InsightsScreen insights() => InsightsScreen(
    onAdd: () {},
    onOpenLent: () {},
    onOpenLargest: (_) {},
    onOpenDay: (_, _) {},
    onOpenCategory: (_) {},
    onOpenPayment: (_) {},
  );

  final screens = <(String, double, Widget Function())>[
    ('history', 1500, () => HistoryScreen(onAdd: () {})),
    ('insights', 4600, insights),
    ('ledger', 964, ledger),
  ];

  for (final (name, height, screen) in screens) {
    testWidgets('$name in every theme', (tester) async {
      final store = name == 'ledger'
          ? await ledgerStore(tester)
          : await sampleStore(tester);
      if (name == 'insights') {
        // Every card, the ones that start hidden too.
        await tester.runAsync(
          () => store.setInsightLayout([
            for (final s in store.insightLayout) s.copyWith(visible: true),
          ]),
        );
      }
      for (final look in AppLook.values) {
        setSize(tester, Size(393, height));
        for (final (mode, brightness, black) in [
          ('dark', Brightness.dark, false),
          ('light', Brightness.light, false),
          ('black', Brightness.dark, true),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            lookApp(store, look, brightness, pureBlack: black, screen: screen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '${look.id} $mode');
          expectFont(tester, 'Google Sans');
          await shoot(tester, kPage, '$name-${look.id}-$mode');
        }
      }
      // Large text, on a narrow phone.
      setSize(tester, Size(360, height * 1.5));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        lookApp(
          store,
          AppLook.ledger,
          Brightness.dark,
          textScale: 1.6,
          screen: screen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await shoot(tester, kPage, '$name-ledger-large');
    });
  }

  testWidgets('ledger: an open loan, groups, events and nothing yet', (
    tester,
  ) async {
    final full = await ledgerStore(tester);
    final empty = await sampleStore(tester, entries: false);
    for (final (width, scale) in [(393.0, 1.0), (360.0, 1.6)]) {
      setSize(tester, Size(width, 964 * scale * scale));
      for (final brightness in Brightness.values) {
        Future<void> show(ExpenseStore store, String section) async {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            lookApp(
              store,
              AppLook.ledger,
              brightness,
              textScale: scale,
              screen: ledger(),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(section));
          await tester.pumpAndSettle();
        }

        Future<void> done(String name) async {
          expect(tester.takeException(), isNull, reason: name);
          await shoot(
            tester,
            kPage,
            'ledger-$name-${brightness.name}${scale > 1 ? '-large' : ''}',
          );
        }

        await show(full, 'Loans');
        await tester.tap(find.text('Ravi'));
        await tester.pumpAndSettle();
        await done('open');
        await show(full, 'Groups');
        await done('groups');
        await show(full, 'Events');
        await tester.tap(find.text('Pokhara trip'));
        await tester.pumpAndSettle();
        await done('events');
        await show(empty, 'Loans');
        await done('none');
      }
    }
  });

  testWidgets('history: scrolled, selecting, searching', (tester) async {
    setSize(tester, const Size(393, 852));
    final store = await sampleStore(tester);
    await tester.pumpWidget(
      lookApp(
        store,
        AppLook.ledger,
        Brightness.light,
        screen: HistoryScreen(onAdd: () {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'history-scrolled');
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Groceries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bus home'));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'history-selecting');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a filter in use, its menu open', (tester) async {
    setSize(tester, const Size(393, 852));
    final store = await sampleStore(tester);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        lookApp(
          store,
          AppLook.ledger,
          brightness,
          screen: HistoryScreen(onAdd: () {}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(tester.takeException(), isNull);
      await shoot(tester, kPage, 'menu-${brightness.name}');
    }
  });

  testWidgets('insights: billions fit, a year of growth stays short', (
    tester,
  ) async {
    setSize(tester, const Size(393, 3400));
    final store = await sampleStore(tester);
    final now = DateTime.now();
    Txn add(String id, String category, double amount, String mode) => Txn(
      id: id,
      type: 'expense',
      amount: amount,
      categoryId: category,
      date: now.millisecondsSinceEpoch,
      mode: mode,
    );
    store.transactions = [
      add('x1', 'transport', 5698559884.96, 'bank'),
      add('x2', 'health', 65886552.09, 'cash'),
      ...store.transactions,
    ];
    await tester.pumpWidget(
      lookApp(store, AppLook.ledger, Brightness.dark, screen: insights()),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('999%+ more', findRichText: true), findsWidgets);
    expect(find.text('6B'), findsWidgets);
    await shoot(tester, kPage, 'insights-huge');
  });

  testWidgets('home: a shortfall is plain text, Today counts everything', (
    tester,
  ) async {
    setSize(tester, const Size(393, 1100));
    final store = await sampleStore(tester);
    await tester.runAsync(
      () => store.setHomeLayout([
        for (final s in store.homeLayout)
          s.copyWith(
            visible: const {
              HomeSection.balance,
              HomeSection.stats,
              HomeSection.safeToSpend,
              HomeSection.todayRing,
            }.contains(s.section),
          ),
      ]),
    );
    Txn add(String id, String category, double amount) => Txn(
      id: id,
      type: 'expense',
      amount: amount,
      categoryId: category,
      date: DateTime.now().millisecondsSinceEpoch,
      mode: 'cash',
    );
    store.transactions = [
      add('x1', 'food', 640),
      add('x2', 'transport', 36000),
      ...store.transactions,
    ];
    await tester.pumpWidget(lookApp(store, AppLook.ledger, Brightness.dark));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await shoot(tester, kPage, 'home-shortfall');
  });
}
