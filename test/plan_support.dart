// Shared setup for the Plan, bill sheet and Safe to spend tests. The day is
// pinned so no result depends on the date or the time of day.
import 'package:expense/app_dates.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final kToday = DateTime(2026, 12, 15, 10);

Future<ExpenseStore> planStore(
  WidgetTester tester, {
  Size size = const Size(412, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => setAppCalendar('ad'));
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await tester.runAsync(store.load);
  return store;
}

Future<String> addBill(
  WidgetTester tester,
  ExpenseStore store,
  String name,
  String anchor, {
  double amount = 1500,
  String repeat = 'month',
  String cal = 'ad',
  int remindDays = -1,
}) async => (await tester.runAsync(
  () => store.addBill(
    name: name,
    amount: amount,
    categoryId: 'bills',
    anchor: anchor,
    repeat: repeat,
    cal: cal,
    mode: 'bank',
    accountId: 'acct_bank',
    remindDays: remindDays,
  ),
))!;

Txn txn(
  String id,
  DateTime date, {
  double amount = 500,
  String note = '',
  String categoryId = 'food',
}) => Txn(
  id: id,
  type: 'expense',
  amount: amount,
  categoryId: categoryId,
  date: date.millisecondsSinceEpoch,
  note: note,
  mode: 'cash',
);

Widget planApp(
  ExpenseStore store, {
  Widget? home,
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) => ChangeNotifierProvider<ExpenseStore>.value(
  value: store,
  child: MaterialApp(
    theme: AppTheme.build(const Color(kDefaultAccent), brightness),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home:
        home ?? PlanScreen(segment: PlanSegment.bills, now: () => kToday),
  ),
);

/// Settles, letting saves (which complete outside the fake clock) finish too.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  // The paid check holds briefly before the row leaves.
  await tester.pump(const Duration(milliseconds: 500));
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}
