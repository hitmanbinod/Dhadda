// Home in every theme: each card and state is drawn in dark, light and pure
// black, at normal and large text, and must neither overflow nor throw.
import 'dart:math' as math;

import 'package:expense/home_layout.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/edit_home_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/looks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'looks_support.dart';

const _page = Key('page');

/// A month like the mock's: rent, food, shopping, an event and a refund. Days
/// past today move to today, so it holds on any date.
Future<ExpenseStore> _sample(
  WidgetTester tester, {
  bool entries = true,
  bool everything = false,
  double limit = 35000,
}) async {
  SharedPreferences.setMockInitialValues({});
  // Made on the real clock: its saves would never finish on the test's own.
  late final ExpenseStore store;
  await tester.runAsync(() async {
    store = ExpenseStore();
    await store.load();
    await store.setUserName('Asha');
    if (limit > 0) await store.setMonthlyLimit(limit);
    if (!entries) return;
    await store.setBudget('food', 8000);
    await store.setBudget('shopping', 4000);
    await store.addProject('Pokhara trip', '');
    final event = store.projects.single.id;
    final now = DateTime.now();
    DateTime on(int day) =>
        DateTime(now.year, now.month, math.min(day, now.day), 9, day);
    var n = 0;
    Txn t(
      int day,
      String category,
      double amount,
      String note, {
      String mode = 'cash',
      String type = 'expense',
      String project = '',
      DateTime? date,
    }) => Txn(
      id: 't${n++}',
      type: type,
      amount: amount,
      categoryId: category,
      date: (date ?? on(day)).millisecondsSinceEpoch,
      note: note,
      mode: mode,
      projectId: project,
    );
    store.transactions = [
      t(29, 'food', 1240, 'Groceries'),
      t(29, 'travel', 45, 'Bus home', mode: 'ewallet'),
      t(28, 'bills', 1350, 'Internet', mode: 'bank'),
      t(28, 'refund', 1200, 'Refund, shoes', type: 'income', mode: 'card'),
      t(15, 'shopping', 900, 'Gifts for home', mode: 'card', project: event),
      t(14, 'food', 1530, 'Boat and lunch', project: event),
      t(13, 'food', 1650, 'Lakeside dinner', mode: 'card', project: event),
      t(12, 'travel', 1400, 'Bus to Pokhara', project: event),
      t(10, 'shopping', 3300, 'Shoes'),
      t(6, 'food', 2430, 'Market'),
      t(5, 'travel', 455, 'Taxi'),
      t(4, 'bills', 1550, 'Water'),
      t(2, 'health', 800, 'Pharmacy'),
      t(1, 'salary', 50800, 'Salary', type: 'income', mode: 'bank'),
      t(1, 'rent', 12000, 'Rent', mode: 'bank'),
      for (var i = 0; i < 28; i++)
        t(
          1,
          'food',
          300.0 + 170 * (i * 7 % 11),
          'Before',
          date: DateTime(now.year, now.month - 1, 1 + i, 9),
        ),
    ];
    String iso(DateTime d) => d.toIso8601String().substring(0, 10);
    for (final (name, amount, days) in [
      ('Electricity', 1550.0, 2),
      ('Rent', 12000.0, 3),
      ('Phone', 500.0, 10),
    ]) {
      await store.addBill(
        name: name,
        amount: amount,
        categoryId: name == 'Rent' ? 'rent' : 'bills',
        anchor: iso(DateTime(now.year, now.month, now.day + days)),
        repeat: 'month',
        cal: 'ad',
        mode: 'bank',
        accountId: 'acct_bank',
        remindDays: -1,
      );
    }
    for (final (person, amount, kind) in [
      ('Ravi', 1200.0, 'lent'),
      ('Maya', 500.0, 'borrowed'),
    ]) {
      kind == 'lent'
          ? await store.addLoan(person: person, amount: amount, date: on(3))
          : await store.addBorrow(person: person, amount: amount, date: on(3));
    }
    if (everything) {
      await store.addGoal(
        name: 'New phone',
        target: 60000,
        targetDate: iso(DateTime(now.year + 1, 6, 28)),
      );
      await store.setHomeLayout([
        for (final s in defaultHomeLayout()) s.copyWith(visible: true),
      ]);
    }
  });
  return store;
}

Widget _home(
  ExpenseStore store,
  AppLook look,
  Brightness brightness, {
  bool pureBlack = false,
  double textScale = 1,
  AppFont font = AppFont.google,
  DateTime? now,
  Widget? screen,
}) => ChangeNotifierProvider<ExpenseStore>.value(
  value: store,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(
      null,
      brightness,
      look: look,
      pureBlack: pureBlack,
      font: font,
    ),
    themeAnimationStyle: AnimationStyle.noAnimation,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(textScale),
      ),
      child: RepaintBoundary(key: _page, child: child),
    ),
    home: Scaffold(
      body:
          screen ??
          HomeScreen(
            onAdd: () {},
            onSeeAll: () {},
            onOpenMonth: (_, _, _) {},
            onOpenOwed: () {},
            now: now == null ? null : () => now,
          ),
    ),
  ),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Every piece of text is in the chosen font: a style that forgets it falls
/// back to the phone's own.
void _expectFont(WidgetTester tester, String family) {
  for (final box in tester.allRenderObjects.whereType<RenderParagraph>()) {
    void check(InlineSpan span, TextStyle? above) {
      if (span is! TextSpan) return;
      final style = above?.merge(span.style) ?? span.style;
      final text = span.text ?? '';
      if (text.trim().isNotEmpty) {
        expect(
          style?.fontFamily,
          anyOf(family, contains('Icons'), contains('Symbols')),
          reason: '"$text"',
        );
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        check(child, style);
      }
    }

    check(box.text, null);
  }
}

void main() {
  setUpAll(loadAppFonts);

  for (final look in AppLook.values) {
    testWidgets('${look.label}: every card, dark, light and pure black', (
      tester,
    ) async {
      _size(tester, const Size(393, 4300));
      final store = await _sample(tester, everything: true);
      for (final (name, brightness, black) in [
        ('dark', Brightness.dark, false),
        ('light', Brightness.light, false),
        ('black', Brightness.dark, true),
      ]) {
        await tester.pumpWidget(
          _home(store, look, brightness, pureBlack: black),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectFont(tester, 'Google Sans');
        await shoot(tester, _page, 'home-${look.id}-$name');
      }
      // Large text, on a narrow phone.
      _size(tester, const Size(360, 6000));
      await tester.pumpWidget(
        _home(store, look, Brightness.dark, textScale: 1.6),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await shoot(tester, _page, 'home-${look.id}-large');
    });
  }

  testWidgets('other states: review, picked, bar, event, over, blank', (
    tester,
  ) async {
    _size(tester, const Size(393, 2500));
    var store = await _sample(tester, limit: 20000);
    final now = DateTime.now();
    await tester.pumpWidget(
      _home(
        store,
        AppLook.ledger,
        Brightness.dark,
        now: DateTime(now.year, now.month, 2),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-review-card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-cat-food')));
    await tester.tap(find.text('Pokhara trip'));
    await tester.pumpAndSettle();
    await shoot(tester, _page, 'states-picked');
    await tester.runAsync(() => store.setHomeRing(false));
    await tester.pumpAndSettle();
    await shoot(tester, _page, 'states-bar');
    expect(tester.takeException(), isNull);

    _size(tester, const Size(393, 852));
    await tester.pumpWidget(const SizedBox());
    store = await _sample(tester, entries: false, limit: 0);
    await tester.pumpWidget(_home(store, AppLook.ledger, Brightness.dark));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-first-use')), findsOneWidget);
    await shoot(tester, _page, 'states-first');
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolled header and an open calendar', (tester) async {
    _size(tester, const Size(393, 852));
    final store = await _sample(tester, everything: true);
    await tester.pumpWidget(_home(store, AppLook.ledger, Brightness.dark));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await shoot(tester, _page, 'scrolled');
    await tester.scrollUntilVisible(
      find.byKey(const Key('home-calendar')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-calendar')));
    await tester.pumpAndSettle();
    await shoot(tester, _page, 'calendar-open');
    expect(tester.takeException(), isNull);
  });

  // The tabs that keep their layout take the theme's colours, corners and font.
  for (final (look, font) in [
    (AppLook.graphite, AppFont.google),
    (AppLook.plum, AppFont.serif),
    (AppLook.midnight, AppFont.nunito),
  ]) {
    testWidgets('the other screens in ${look.label}, ${font.label}', (
      tester,
    ) async {
      _size(tester, const Size(393, 1600));
      final store = await _sample(tester);
      final engine = LinkEngine(store);
      addTearDown(engine.stop);
      for (final (name, screen) in <(String, Widget)>[
        ('history', HistoryScreen(onAdd: () {})),
        ('insights', InsightsScreen(onAdd: () {})),
        ('ledger', const LentScreen()),
        ('plan', const PlanScreen()),
        ('settings', SettingsScreen(engine: engine)),
        ('edit-home', const EditHomeScreen()),
      ]) {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            _home(store, look, brightness, font: font, screen: screen),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: name);
          _expectFont(tester, font.family!);
          await shoot(tester, _page, '$name-${look.id}-${brightness.name}');
        }
      }
    });
  }
}
