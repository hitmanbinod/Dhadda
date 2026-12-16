import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/choice_grid.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The amount box sits 24dp below the Expense/Income tabs and the capital
/// letters of "Category" start 24dp below the box.
void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Widget shell(ExpenseStore store, Widget child) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: child),
        ),
      );

  /// Top of the capital letters of the "Category" title. A line box is taller
  /// than the letters, so this takes the paragraph's real alphabetic baseline
  /// (any font) and goes up one cap height (0.71 of the size, Roboto) from it.
  double categoryCapTop(WidgetTester tester) {
    final title = find.descendant(
      of: find.byType(FormSectionTitle),
      matching: find.text('Category'),
    );
    final para = tester.renderObject<RenderParagraph>(title);
    final top = para.localToGlobal(Offset.zero).dy;
    final baseline = para.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    )!;
    final size = para.textScaler.scale(para.text.style!.fontSize!);
    return top + baseline - size * FormSectionTitle.capHeightRatio;
  }

  Future<void> check(
    WidgetTester tester, {
    bool expense = true,
    Txn? txn,
    double scale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 1400);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await freshStore();
    if (!expense) await store.ensureIncomeCategories();
    await tester.pumpWidget(
      shell(
        store,
        AddScreen(
          onSaved: () {},
          initialIsExpense: expense,
          txn: txn == null
              ? null
              : Txn(
                  id: txn.id,
                  type: txn.type,
                  amount: txn.amount,
                  categoryId: store.categories.first.id,
                  date: txn.date,
                ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tabs = tester.getRect(find.byType(SegmentedTabs));
    final box = tester.getRect(find.byKey(const Key('amount-box')));
    final above = box.top - tabs.bottom;
    final below = categoryCapTop(tester) - box.bottom;
    // ignore: avoid_print
    print('gaps tabs->box $above, box->Category caps $below (x$scale)');
    expect(above, closeTo(24, 1));
    expect(below, closeTo(24, 1));
  }

  testWidgets('Add expense: 24dp above and below the amount box', (t) async {
    await check(t);
  });

  testWidgets('Add income: 24dp above and below the amount box', (t) async {
    await check(t, expense: false);
  });

  testWidgets('Edit expense: 24dp above and below the amount box', (t) async {
    await check(
      t,
      txn: Txn(
        id: 'e1',
        type: 'expense',
        amount: 120,
        categoryId: '',
        date: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  });

  testWidgets('the gaps hold at a larger text size', (t) async {
    await check(t, scale: 1.3);
  });
}
