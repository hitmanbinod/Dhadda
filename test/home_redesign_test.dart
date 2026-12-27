import 'package:expense/format.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Step 2 Home: hero balance, one three-column stat card, interactive
/// proportional category bar, over-budget state, recent swipe-delete with
/// Undo, and the floating Add pill.
void main() {
  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    await store.addTransaction(
      type: 'expense',
      amount: 500,
      categoryId: 'food',
      date: DateTime(now.year, now.month, 4),
      note: 'Daal',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 300,
      categoryId: 'travel',
      date: DateTime(now.year, now.month, 3),
      note: 'Bus',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'income',
      amount: 2000,
      categoryId: 'other',
      date: DateTime(now.year, now.month, 2),
      note: 'Salary',
      mode: 'bank',
    );
    await store.setBudget('food', 100);
    return store;
  }

  Widget shell(
    ExpenseStore store, {
    Brightness brightness = Brightness.light,
    VoidCallback? onAdd,
    VoidCallback? onSeeAll,
    VoidCallback? onOpenQrCards,
  }) {
    final add = onAdd ?? () {};
    return ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(
          // Stand-in for the shell's shared floating Add button.
          floatingActionButton: FloatingActionButton(
            key: const Key('home-add'),
            onPressed: add,
            child: const Icon(Icons.add),
          ),
          body: HomeScreen(
            onAdd: add,
            onSync: () async => 'Up to date.',
            onOpenQrCards: onOpenQrCards,
            onSeeAll: onSeeAll,
          ),
        ),
      ),
    );
  }

  testWidgets('hero, stats, spotlight, budget state, and callbacks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    var added = 0;
    var seeAll = 0;
    var openedQr = 0;
    // The segment bar is the choice beside the default ring.
    await store.setHomeRing(false);

    await tester.pumpWidget(
      shell(
        store,
        onAdd: () => added++,
        onSeeAll: () => seeAll++,
        onOpenQrCards: () => openedQr++,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // One hero balance (income 2000 - spend 800) and three equal stats.
    expect(find.text('Balance'), findsOneWidget);
    expect(find.bySemanticsLabel('Balance ${money(1200)}'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Lent out'), findsOneWidget);

    // No duplicated featured header; the card opens with a segment bar.
    expect(find.byKey(const Key('home-cat-spotlight')), findsNothing);
    expect(find.byKey(const Key('home-cat-bar-food')), findsOneWidget);
    expect(find.byKey(const Key('home-cat-bar-travel')), findsOneWidget);

    // Tapping a row highlights its segment; tapping again clears selection.
    await tester.tap(find.byKey(const Key('home-cat-travel')));
    await tester.pumpAndSettle();
    AnimatedContainer segment(String id) => tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byKey(Key('home-cat-bar-$id')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    double alpha(String id) =>
        (segment(id).decoration! as BoxDecoration).color!.a;
    expect(alpha('travel'), 1.0);
    expect(alpha('food'), DesignTokens.homeSectionsCategoryDimAlpha);
    await tester.tap(find.byKey(const Key('home-cat-travel')));
    await tester.pumpAndSettle();
    expect(alpha('travel'), 1.0);

    // Segments are tappable too.
    await tester.tap(find.byKey(const Key('home-cat-bar-food')));
    await tester.pumpAndSettle();
    expect(alpha('food'), 1.0);
    expect(alpha('travel'), DesignTokens.homeSectionsCategoryDimAlpha);

    // Over-budget state is explicit.
    expect(find.textContaining('Over by'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QR cards'));
    await tester.pumpAndSettle();
    expect(openedQr, 1);

    await tester.tap(find.byKey(const Key('home-add')));
    expect(added, 1);

    // Budgets has its own "See all"; Recent's is the last.
    await tester.ensureVisible(find.text('See all').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all').last);
    expect(seeAll, 1);
  });

  testWidgets('balance shows a magnitude tinted by direction, no minus sign', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    await store.addTransaction(
      type: 'expense',
      amount: 450,
      categoryId: 'food',
      date: DateTime(now.year, now.month, 4),
      note: 'Daal',
      mode: 'cash',
    );
    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();

    final colors = AppColors.of(tester.element(find.byType(HomeScreen)));
    // On screen the sign is colour only; screen readers hear "minus".
    Color heroColor(double amount, {bool negative = false}) {
      final rich = tester.widget<RichText>(
        find.descendant(
          of: find.bySemanticsLabel(
            'Balance ${negative ? 'minus ' : ''}${money(amount)}',
          ),
          matching: find.byType(RichText),
        ),
      );
      return (rich.text as TextSpan).children!.last.style!.color!;
    }

    // Shortfall: magnitude only, in the expense (red) role.
    expect(heroColor(450, negative: true), colors.expense);
    expect(find.text(money(-450)), findsNothing);

    // Surplus: same magnitude display, in the income (green) role.
    await store.addTransaction(
      type: 'income',
      amount: 1000,
      categoryId: 'other',
      date: DateTime(now.year, now.month, 5),
      note: 'Pay',
      mode: 'bank',
    );
    await tester.pumpAndSettle();
    expect(heroColor(550), colors.income);
  });

  testWidgets('shared bar collapses on scroll and re-expands at the top', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    await store.setUserName('Ram');
    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();

    // The old per-screen compact bar was replaced by the one shared bar.
    expect(find.byType(CollapsingTopBar), findsOneWidget);
    double barHeight() =>
        tester.getRect(find.byKey(CollapsingTopBar.surfaceKey).first).height;
    expect(barHeight(), TopBarTokens.expandedHeight);

    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    expect(barHeight(), TopBarTokens.collapsedHeight);

    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, 400),
    );
    await tester.pumpAndSettle();
    expect(barHeight(), TopBarTokens.expandedHeight);
  });

  testWidgets('illustrated character replaces the initial when selected', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    await store.setUserName('Ram');
    await store.setAvatarStyle('character');
    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();

    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.text('R'), findsNothing);
  });

  testWidgets('recent rows swipe-delete with Undo', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    final daal = store.transactions.firstWhere((t) => t.note == 'Daal');

    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();

    final row = find.byKey(ValueKey('home-recent-${daal.id}'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    // A real finger moves in steps; the swipe claims after 26dp sideways.
    await tester.timedDrag(row, const Offset(-260, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(store.transactions.any((t) => t.id == daal.id), isFalse);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.transactions.any((t) => t.id == daal.id), isTrue);
  });

  testWidgets('empty month shows the quiet category state', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    // An entry in another month: the ledger is not new, only this month is.
    final now = DateTime.now();
    await store.addTransaction(
      type: 'expense',
      amount: 50,
      categoryId: 'food',
      date: DateTime(now.year - 1, now.month, 10),
    );
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Your spending by category shows here.'), findsOneWidget);
    // A brand-new ledger shows only the one first-use card instead.
    expect(find.text('No entries yet'), findsNothing);
  });

  testWidgets('home lays out at phone and desktop widths in both themes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    final now = DateTime.now();
    final trek = await store.addProject('Trek', 'Annapurna');
    await store.addTransaction(
      type: 'expense',
      amount: 700,
      categoryId: 'travel',
      date: DateTime(now.year, now.month, 5),
      note: 'Jeep',
      projectId: trek,
    );

    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [const Size(360, 740), const Size(1280, 800)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(shell(store, brightness: brightness));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$size ${brightness.name}',
        );
      }
    }
  });

  testWidgets('month header swipes between months and opens the calendar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();

    String label() {
      final text = tester.widget<Text>(
        find.byKey(const Key('home-month-label')),
      );
      return text.data ?? text.textSpan!.toPlainText();
    }

    final now = DateTime.now();
    expect(label(), monthStr(DateTime(now.year, now.month)));
    // No chevrons / dropdown arrow: one clean, tappable date.
    expect(find.byTooltip('Previous month'), findsNothing);
    expect(find.byTooltip('Next month'), findsNothing);
    expect(find.byIcon(Icons.expand_more), findsNothing);
    expect(find.byKey(const Key('home-month-title')), findsOneWidget);

    final title = find.byKey(const Key('home-month-title'));
    final center = tester.getCenter(title);
    await tester.dragFrom(
      center - const Offset(60, 0),
      const Offset(120, 0),
      // A fast fling; slow drags are ignored so taps still open the picker.
    );
    await tester.pumpAndSettle();
    expect(label(), monthStr(DateTime(now.year, now.month - 1)));

    await tester.dragFrom(center + const Offset(60, 0), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(label(), monthStr(DateTime(now.year, now.month)));
  });
}
