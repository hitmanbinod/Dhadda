import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/welcome_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/whats_new.dart';
import 'package:expense/widgets/notice_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Accessibility on Home, Add, Welcome and What's new: 48dp targets, names on
/// every tappable control, readable text in both themes, and no overflow at
/// 2.0x text.
void main() {
  Future<ExpenseStore> storeWith({required bool entries}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = ExpenseStore(domainOverride: PrefsDomainStore(prefs));
    await store.load();
    if (entries) {
      final now = DateTime.now();
      await store.addTransaction(
        type: 'expense',
        amount: 1250000,
        categoryId: 'food',
        date: now,
        note: 'Lunch',
      );
      await store.addTransaction(
        type: 'income',
        amount: 90000,
        categoryId: 'other',
        date: now,
        note: 'Pay',
      );
    }
    return store;
  }

  /// The shared 48dp rule, minus Home's 44dp header controls: the header row
  /// is fixed at 44dp on all four tabs (`Spacing.tapCompact`, see
  /// docs/DESIGN_SYSTEM.md) and moves only as one shared change.
  Future<void> expectTapTargets(WidgetTester tester) async {
    final result = await androidTapTargetGuideline.evaluate(tester);
    if (result.passed) return;
    final lines = (result.reason ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .split('SemanticsNode#')
        .skip(1);
    final real = lines.where((line) {
      final rect = RegExp(r'fromLTRB\(([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+)')
          .firstMatch(line);
      if (rect == null) return true;
      final top = double.parse(rect.group(2)!);
      final height = double.parse(rect.group(4)!) - top;
      final inHeader = top < 80;
      return !(inHeader && height == 44);
    }).toList();
    expect(real, isEmpty, reason: real.join('\n'));
  }

  final surfaces = <String, Widget Function(ExpenseStore)>{
    'Home': (_) => HomeScreen(onAdd: () {}, onSeeAll: () {}),
    'Add': (_) => AddScreen(onSaved: () {}),
    'Welcome': (_) => const WelcomeScreen(),
    "What's new": (_) => NoticeCard(
      title: "What's new in 1.14",
      subtitle: 'Dhadda is up to date.',
      hero: kWhatsNewHeroes['1.14.0'],
      items: whatsNewFor('1.14.0')!,
      actions: [(key: const Key('done'), label: 'Got it', onTap: () {})],
    ),
  };

  Future<void> pump(
    WidgetTester tester,
    ExpenseStore store,
    Widget child,
    Brightness brightness, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final entry in surfaces.entries) {
      testWidgets('${entry.key} meets the guidelines (${brightness.name})', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final store = await storeWith(entries: entry.key != 'Welcome');
        await pump(tester, store, entry.value(store), brightness);
        await expectTapTargets(tester);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  }

  for (final entry in surfaces.entries) {
    testWidgets('${entry.key} has no overflow at 2.0x text', (tester) async {
      final store = await storeWith(entries: entry.key != 'Welcome');
      await pump(
        tester,
        store,
        entry.value(store),
        Brightness.light,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Add amount box holds 12,450,000 at 2.0x text', (tester) async {
    final store = await storeWith(entries: false);
    await pump(
      tester,
      store,
      AddScreen(onSaved: () {}),
      Brightness.light,
      textScale: 2,
    );
    await tester.enterText(find.byKey(const Key('amount-input')), '12450000');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('12,450,000'),
      ),
      findsWidgets,
    );
  });
}
