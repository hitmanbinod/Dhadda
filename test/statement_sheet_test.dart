// "Import statement": the Settings row, the sheet for each kind of file and
// its messages. The picker is replaced and all data is made up.
import 'dart:convert';
import 'dart:io';

import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/sync/statement_import.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/check_circle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _text(String s) => Uint8List.fromList(utf8.encode(s));

final _esewa = File('test/fixtures/esewa_statement.xls').readAsBytesSync();

const _bankCsv =
    'Date,Description,Debit,Credit\n'
    '2026-12-19,CORNER BAKERY,220,\n'
    '2026-12-18,FUEL STATION 12,1500,\n'
    '2026-12-18,SALARY,,52000\n';

const _openCsv =
    'Date,Description,Debit,Credit\n'
    '04/12/2026,CORNER BAKERY,220,\n';

const _ownCsv =
    'date,type,amount,category,mode,note\n'
    '2026-12-05T09:00:00.000,expense,99,Travel,ewallet,\n';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sms = MethodChannel('expense/sms');
  final smsCalls = <String>[];
  Uint8List? picked;
  final real = pickStatement;

  setUp(() {
    smsCalls.clear();
    picked = null;
    pickStatement = () async => picked;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sms, (call) async {
          smsCalls.add(call.method);
          return false;
        });
  });
  tearDown(() {
    pickStatement = real;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(sms, null);
  });

  Future<ExpenseStore> newStore() async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    return s;
  }

  Future<void> open(
    WidgetTester tester,
    ExpenseStore store,
    Uint8List? bytes, {
    Size size = const Size(420, 1800),
  }) async {
    picked = bytes;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => importStatement(context, store),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  final cta = find.byKey(const Key('sms-review-save'));

  testWidgets('eSewa: one question for the bank, then add and undo', (
    tester,
  ) async {
    final s = await newStore();
    await open(tester, s, _esewa);
    expect(find.text('From eSewa'), findsOneWidget);
    // Five payments ready, and one question for the two loads.
    expect(find.text('5 ready · 1 to check'), findsOneWidget);
    expect(find.text('Between your own accounts?'), findsOneWidget);
    expect(find.text('From Sample Bank'), findsOneWidget);
    expect(find.text('2 times in this statement'), findsOneWidget);
    expect(find.text('रू 61'), findsOneWidget);
    expect(find.text('in total'), findsOneWidget);
    expect(find.byKey(const Key('sms-ask-quote')), findsNothing);
    expect(find.text('Other · E-wallet'), findsWidgets);
    await tapText(tester, 'Left out');
    expect(find.text('Not completed'), findsOneWidget);
    expect(find.text('Paid for Sample Shop 7 · CANCELED'), findsOneWidget);

    await tapText(tester, 'Yes');
    expect(s.ownAccounts, ['Sample Bank']);
    expect(find.text('Between your own accounts?'), findsNothing);
    await tapText(tester, 'Moved between your accounts');
    expect(find.text('Sample Bank to eSewa'), findsNWidgets(2));

    await tapText(tester, 'Add 5');
    expect(s.transactions, hasLength(5));
    expect(find.text('Added 5 from eSewa'), findsOneWidget);
    // A statement is not a scan: nothing waits for review.
    expect(s.smsToCheck, 0);
    await tapText(tester, 'Undo');
    expect(s.transactions, isEmpty);

    // Remembered: the next import asks nothing.
    await tapText(tester, 'go');
    expect(find.text('Between your own accounts?'), findsNothing);
    await tapText(tester, 'Add 5');

    await tapText(tester, 'go');
    expect(find.text('Everything in that file is already added.'),
        findsOneWidget);
    expect(cta, findsNothing);
    // No SMS access is asked for or looked at.
    expect(smsCalls, isEmpty);
  });

  testWidgets('a CSV from a bank, and what is already added', (tester) async {
    final s = await newStore();
    await open(tester, s, _text(_bankCsv));
    expect(find.text('From a CSV file'), findsOneWidget);
    expect(find.text('3 ready'), findsOneWidget);
    expect(find.text('CORNER BAKERY'), findsOneWidget);
    expect(find.textContaining('· Bank'), findsNWidgets(3));
    await tapText(tester, 'Add 3');
    expect(find.text('Added 3 from a CSV file'), findsOneWidget);
    picked = _text('${_bankCsv}2026-12-20,NEW SHOP,10,\n');
    await tapText(tester, 'go');
    expect(find.text('1 ready · 3 already added'), findsOneWidget);
  });

  testWidgets('Dhadda’s own CSV is titled by the category', (tester) async {
    final s = await newStore();
    await open(tester, s, _text(_ownCsv));
    expect(find.text('From Dhadda’s CSV'), findsOneWidget);
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('Travel · E-wallet'), findsOneWidget);
  });

  testWidgets('the date is asked first, and Add waits for it', (tester) async {
    final s = await newStore();
    await open(tester, s, _text(_openCsv));
    expect(find.text('Which date is 04/12/2026?'), findsOneWidget);
    expect(find.text('The file doesn’t say'), findsOneWidget);
    expect(find.text('Used for every row'), findsOneWidget);
    expect(tester.widget<FilledButton>(cta).enabled, isFalse);
    await tapText(tester, '12 April');
    expect(find.text('Which date is 04/12/2026?'), findsNothing);
    await tapText(tester, 'Add 1');
    expect(s.transactions.single.dateTime, DateTime(2026, 4, 12, 12));
    expect(find.text('4 December'), findsNothing);
  });

  testWidgets('messages for a file that cannot be read', (tester) async {
    final s = await newStore();
    for (final (bytes, message) in [
      (
        _text('just a note'),
        'That file isn’t a statement Dhadda can read.',
      ),
      (
        _text('Date,Description,Balance\n2026-12-01,a,5\n'),
        'Dhadda can’t find the date or amount columns in that file.',
      ),
      (
        _text('Date,Description,Debit,Credit,Currency\n2026-12-01,a,5,,USD\n'),
        'That statement is in USD, and Dhadda is set to NPR.',
      ),
      (
        _text('Date,Description,Debit,Credit\n2026-12-01,a,five,\n'),
        'Some rows couldn’t be read, so nothing was added.',
      ),
    ]) {
      await open(tester, s, bytes);
      expect(find.text(message), findsOneWidget);
      expect(cta, findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
    await open(tester, s, null);
    expect(find.byType(SnackBar), findsNothing);
    expect(s.transactions, isEmpty);
  });

  testWidgets('hidden amounts mask the left out line', (tester) async {
    final s = await newStore();
    await s.setHideBalance(true);
    await open(tester, s, _esewa);
    await tapText(tester, 'Left out');
    expect(find.text('Paid for Sample Shop •••• · CANCELED'), findsOneWidget);
    expect(find.textContaining('61'), findsNothing);
  });

  testWidgets('320dp at 2x: nothing overflows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final s = await newStore();
    for (final bytes in [_esewa, _text(_openCsv)]) {
      await open(tester, s, bytes, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      final body = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      for (var i = 0; i < 14; i++) {
        await tester.drag(body, const Offset(0, -250));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a long file is built as it scrolls, and Select all', (
    tester,
  ) async {
    final s = await newStore();
    final csv = [
      'Date,Description,Debit,Credit',
      for (var i = 0; i < 300; i++) '2026-12-01,SHOP $i,${10 + i},',
    ].join('\n');
    await open(tester, s, _text(csv), size: const Size(420, 800));
    expect(find.byType(CheckCircle).evaluate().length, lessThan(30));
    expect(find.text('Add 300'), findsOneWidget);
    await tester.tap(find.byTooltip('Unselect all'));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('the Settings row opens the picker; a second tap does not', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 5200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final s = await newStore();
    final engine = LinkEngine(s);
    addTearDown(engine.stop);
    var picks = 0;
    pickStatement = () async {
      picks++;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return _text(_bankCsv);
    };
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: s,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: SettingsScreen(engine: engine),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-backup')));
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('settings-import-statement'));
    expect(
      find.descendant(of: row, matching: find.byIcon(renderIcon(AppIcons.statement))),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(row).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const Key('settings-import'))).dy,
      ),
    );
    await tester.tap(row);
    await tester.pump();
    await tester.tap(row);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(picks, 1);
    expect(find.text('From a CSV file'), findsOneWidget);
  });
}
