// The "What was this for?" sheet over another app. Channels are mocked.
import 'dart:convert';

import 'package:expense/ask_sheet.dart';
import 'package:expense/models.dart';
import 'package:expense/security.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('expense/ask_sheet');
  final jobs = <String>[];
  var closed = 0;
  Map<String, Object?>? payment;

  Map<String, Object?> spent({bool income = false}) => {
    'key': 'k1',
    'date': 5,
    'subtitle': 'Spent रू 400 · Hari Thapa',
    'income': income,
    'selected': null,
    'categories': [
      const Category(
        id: 'food',
        name: 'Food & Drinks',
        icon: 0xe532,
        color: 0xFFE65100,
      ).toJson(),
    ],
    'emoji': <String, String>{},
    'symbol': 'रू',
    'theme': <String, Object?>{'mode': 'dark'},
  };

  setUp(() {
    jobs.clear();
    closed = 0;
    payment = spent();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          if (call.method == 'payment') return payment;
          if (call.method == 'job') jobs.add(call.arguments as String);
          if (call.method == 'close') closed++;
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, null),
  );

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const AskSheetApp());
    await tester.pumpAndSettle();
  }

  testWidgets('the tiles, New and both rows', (tester) async {
    await pump(tester);
    expect(find.text('What was this for?'), findsOneWidget);
    expect(find.text('Spent रू 400 · Hari Thapa'), findsOneWidget);
    expect(find.byKey(const ValueKey('category-food')), findsOneWidget);
    expect(find.byKey(const Key('add-new-category')), findsOneWidget);
    expect(find.text('Moved between my accounts'), findsOneWidget);
    expect(find.text('Not an expense'), findsOneWidget);
  });

  for (final (key, job) in [
    (const ValueKey('category-food'), '"do":"answer","cat":"food"'),
    (const ValueKey('ask-moved'), '"do":"moved"'),
    (const ValueKey('ask-skip'), '"do":"skip"'),
  ]) {
    testWidgets('one tap on ${key.value} sends the job and closes', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      expect(jobs.single, '{"key":"k1","date":5,$job}');
      expect(closed, 1);
    });
  }

  testWidgets('money received says so', (tester) async {
    payment = spent(income: true);
    await pump(tester);
    expect(find.text('Not an income'), findsOneWidget);
  });

  testWidgets('dismissed: closed and nothing sent', (tester) async {
    await pump(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(jobs, isEmpty);
    expect(closed, 1);
  });

  testWidgets('a payment that is gone closes at once', (tester) async {
    payment = null;
    await pump(tester);
    expect(find.text('What was this for?'), findsNothing);
    expect(closed, 1);
  });

  testWidgets('with the app lock on, the PIN comes first', (tester) async {
    SharedPreferences.setMockInitialValues({
      PinVault.storageKey: PinVault.hashOf('1234'),
    });
    await pump(tester);
    expect(find.text('Dhadda - Locked'), findsOneWidget);
    expect(find.text('What was this for?'), findsNothing);
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('What was this for?'), findsOneWidget);
  });

  testWidgets('New asks for a name, then sends it with the job', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Pets');
    await tester.pump();
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();
    final job = jsonDecode(jobs.single) as Map<String, dynamic>;
    expect(job['do'], 'newCategory');
    expect(job['name'], 'Pets');
    expect(job['key'], 'k1');
    expect(closed, 1);
  });
}
