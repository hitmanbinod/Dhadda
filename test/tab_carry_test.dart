// A tap that opens History carries the page, the tapped name lands on its
// filter, and Back returns to the tap.
import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/rolling_amount.dart';
import 'package:expense/widgets/share_row.dart';
import 'package:expense/widgets/tab_carry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;

/// A highlight or a travelling name is a rounded shape; the page left is a
/// square picture.
final paintsNothingButTheFade = isNot(paints..rrect());

void main() {
  Future<ExpenseStore> open(WidgetTester tester, {bool still = false}) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'welcomed_v1': true});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    store.transactions = synthetic(store);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          navigatorKey: kRootNavigatorKey,
          theme: AppTheme.build(const Color(0xFF28638A), Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: child!,
          ),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  int shown(WidgetTester tester) =>
      tester.widget<IndexedStack>(find.byType(IndexedStack).first).index!;

  AppFilterChip chip(WidgetTester tester, String label) => tester.widget(
    find.widgetWithText(AppFilterChip, label).hitTestable().first,
  );

  Future<bool> back(WidgetTester tester) =>
      tester.binding.handlePopRoute();

  double hidden(WidgetTester tester, CarryTo id) => tester
      .widget<Opacity>(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (w) => w is CarryTarget && w.id == id,
                skipOffstage: false,
              ),
              matching: find.byType(Opacity, skipOffstage: false),
            )
            .first,
      )
      .opacity;

  /// Frame by frame, as on a phone: one long frame only pauses the carry.
  Future<void> run(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  final over = find.byWidgetPredicate(
    (w) => w is CustomPaint && '${w.painter.runtimeType}' == '_CarryPainter',
  );

  testWidgets('Spent carries to the type filter, Back returns', (tester) async {
    await open(tester);
    await tester.tap(find.text('Spent').hitTestable().first);
    await tester.pump();
    expect(shown(tester), 0, reason: 'History is prepared out of sight');
    await tester.pump();
    await tester.pump();
    expect(shown(tester), 1, reason: 'there from the first frame');
    expect(over, paints..drawImageRect(), reason: 'under Home, fading');
    await run(tester, 60);
    bool rolls() => find
        .descendant(
          of: find.byType(RollingAmount),
          matching: find.byType(FractionalTranslation),
        )
        .evaluate()
        .isNotEmpty;
    expect(rolls(), isTrue, reason: 'the totals roll while the name flies');
    expect(hidden(tester, CarryTo.type), 0);
    await run(tester, 440);
    expect(hidden(tester, CarryTo.type), 1, reason: 'the name has landed');
    expect(over, findsNothing, reason: 'and nothing marks it');
    await run(tester, 40);
    expect(rolls(), isFalse, reason: 'they land with it');
    await tester.pumpAndSettle();
    expect(chip(tester, 'Expense').active, isTrue);

    expect(await back(tester), isTrue);
    // Only the glide: once Home is in, nothing is drawn over it, so nothing
    // on it is pointed out.
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(over, findsOneWidget);
    await run(tester, 100);
    expect(over, paintsNothingButTheFade);
    await run(tester, 200);
    expect(over, findsNothing);
    await tester.pumpAndSettle();
    expect(shown(tester), 0);
    // The next Back is the system's: it leaves the app.
    expect(await back(tester), isFalse);
  });

  testWidgets('a slow frame pauses the carry, it does not skip', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Spent').hitTestable().first);
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(over, findsOneWidget, reason: 'one frame is at most 33 ms of it');
    await tester.pumpAndSettle();
    expect(shown(tester), 1);
    expect(over, findsNothing);
  });

  testWidgets('a category lands on a pill that is fully in view', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Insights').hitTestable().last);
    await tester.pumpAndSettle();
    final rows = find.byType(ShareRow);
    final row = rows.first;
    for (var i = 0; i < 20 && rows.hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(190, 600), const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final at = tester.getRect(row);
    final name = tester.widget<ShareRow>(row).title;
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(shown(tester), 1);
    final pill = find.widgetWithText(AppFilterChip, name).hitTestable().first;
    expect(tester.getRect(pill).right, lessThanOrEqualTo(393));
    expect(tester.widget<AppFilterChip>(pill).active, isTrue);

    await back(tester);
    await tester.pumpAndSettle();
    expect(shown(tester), 2);
    expect(tester.getRect(row), at, reason: 'the same spot as before');
  });

  testWidgets('the bottom bar cuts, and forgets the way back', (tester) async {
    await open(tester);
    await tester.tap(find.text('Spent').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insights').hitTestable().last);
    await tester.pump();
    expect(shown(tester), 2, reason: 'one frame, as before');
    await tester.pumpAndSettle();
    expect(await back(tester), isFalse);
  });

  testWidgets('a bar tap during the carry wins', (tester) async {
    await open(tester);
    await tester.tap(find.text('Spent').hitTestable().first);
    await tester.pump();
    await tester.tap(find.text('Ledger').hitTestable().last);
    await tester.pump();
    expect(shown(tester), 3);
    await tester.pumpAndSettle();
    expect(shown(tester), 3);
    expect(hidden(tester, CarryTo.type), 1);
  });

  testWidgets('no filter, no name: Lent out only leads to Ledger', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Lent out').hitTestable().first);
    await tester.pumpAndSettle();
    expect(shown(tester), 3);
    await back(tester);
    await tester.pumpAndSettle();
    expect(shown(tester), 0);
  });

  testWidgets('remove animations: the page swaps at once', (tester) async {
    await open(tester, still: true);
    await tester.tap(find.text('Spent').hitTestable().first);
    await tester.pump();
    expect(shown(tester), 1);
    await tester.pumpAndSettle();
    await back(tester);
    await tester.pump();
    expect(shown(tester), 0);
  });
}
