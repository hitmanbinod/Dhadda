// Transaction details' "From SMS" part and "What was this?". Made-up data only.
import 'dart:io';

import 'package:expense/models.dart';
import 'package:expense/receipts.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Receipts extends ReceiptStore {
  _Receipts() : super(Directory('unused-receipts'));

  final List<String> removed = [];

  @override
  Future<void> removeEntry(String entryId) async => removed.add(entryId);
}

const _sender = 'SBL_Alert';
const _body =
    'Dear RAM, AC 0###00004321, NPR 70.00 withdrawn on 25/12/2026 11:26:40 '
    'for QR Payment to SHREE KIRANA PASAL - garlic Siddhartha Bank';
final _date = DateTime(2026, 12, 25, 11, 28).millisecondsSinceEpoch;

void main() {
  const channel = MethodChannel('expense/sms');
  late ExpenseStore store;
  late _Receipts receipts;
  late bool allowed;
  late List<Map<String, Object>> inbox;
  late List<String> calls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    receipts = _Receipts();
    ReceiptStore.debugOverride(receipts);
    allowed = true;
    inbox = [
      {'id': '1', 'sender': _sender, 'body': _body, 'date': _date},
    ];
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'hasPermission') return allowed;
          if (call.method == 'readAt') return inbox;
          return null;
        });
  });

  tearDown(() {
    ReceiptStore.debugOverride(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  /// An entry made from the message ([charge] for its bank charge); typed
  /// when [captured] is false.
  Future<Txn> entry(
    WidgetTester tester, {
    String type = 'expense',
    String sender = _sender,
    bool captured = true,
    bool charge = false,
  }) async {
    final txn = Txn(
      id: 'e1',
      type: type,
      amount: 70,
      categoryId: type == 'income' ? 'salary' : 'food',
      date: _date,
      note: 'garlic',
      mode: 'bank',
      projectId: '',
      merchant: type == 'income' ? null : 'Shree Kirana Pasal',
    );
    final id = captureId(sender, _body, _date);
    await tester.runAsync(
      () => store.saveCaptured(
        entries: [txn],
        records: [
          if (captured)
            CaptureRecord(
              id: charge ? chargeId(id) : id,
              textKey: 'text',
              refKey: '',
              amount: 70,
              isIncome: type == 'income',
              date: _date,
              txnId: txn.id,
              status: 'added',
            ),
        ],
      ),
    );
    return txn;
  }

  Future<void> open(
    WidgetTester tester,
    Txn txn, {
    Size size = const Size(412, 1400),
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool reduce = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EntryDetailsScreen(store: store, txn: txn),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await settle(tester);
  }

  final what = find.byKey(const Key('sms-origin-what'));
  final original = find.byKey(const Key('sms-origin-original'));
  final message = find.byKey(const Key('sms-origin-text'));
  String shown(WidgetTester tester) =>
      tester.widget<SelectableText>(message).textSpan!.toPlainText();

  testWidgets('found: bank and ending; the message opens in place', (
    tester,
  ) async {
    await open(tester, await entry(tester));
    expect(find.text('From SMS'), findsOneWidget);
    expect(find.text('Bank'), findsWidgets);
    expect(find.text('Siddhartha Bank ••4321'), findsOneWidget);
    expect(what, findsOneWidget);
    expect(message, findsNothing);
    // Between the details card and Receipt.
    final heading = tester.getTopLeft(find.text('From SMS')).dy;
    expect(heading, greaterThan(tester.getTopLeft(find.text('Note')).dy));
    expect(
      tester.getTopLeft(find.byKey(const Key('details-receipt-camera'))).dy,
      greaterThan(tester.getBottomLeft(original).dy),
    );

    await tapOn(tester, original);
    expect(shown(tester), _body);
    expect(find.textContaining('Dhadda keeps no copy.'), findsOneWidget);
    await tapOn(tester, original);
    expect(message, findsNothing);
  });

  testWidgets('a wallet sender reads Wallet', (tester) async {
    inbox = [
      {'id': '1', 'sender': 'eSewa', 'body': _body, 'date': _date},
    ];
    await open(tester, await entry(tester, sender: 'eSewa'));
    expect(find.text('Wallet'), findsOneWidget);
  });

  testWidgets('a charge entry finds the message that stated it', (tester) async {
    await open(tester, await entry(tester, charge: true));
    expect(find.text('From SMS'), findsOneWidget);
  });

  testWidgets('not in the inbox: Imported, with only the question', (
    tester,
  ) async {
    inbox = [
      {'id': '2', 'sender': _sender, 'body': 'Something else', 'date': _date},
    ];
    await open(tester, await entry(tester));
    expect(find.text('Imported'), findsOneWidget);
    expect(find.text('From SMS'), findsNothing);
    expect(what, findsOneWidget);
    expect(original, findsNothing);
  });

  testWidgets('no permission: Imported, and nothing is read or asked', (
    tester,
  ) async {
    allowed = false;
    await open(tester, await entry(tester));
    expect(find.text('Imported'), findsOneWidget);
    expect(calls, ['hasPermission']);
  });

  testWidgets('a typed entry has no such part', (tester) async {
    await open(tester, await entry(tester, captured: false));
    expect(find.text('From SMS'), findsNothing);
    expect(find.text('Imported'), findsNothing);
    expect(what, findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('hidden amounts mask the digits', (tester) async {
    await tester.runAsync(() => store.setHideBalance(true));
    await open(tester, await entry(tester));
    await tapOn(tester, original);
    expect(shown(tester), isNot(matches(r'\d')));
    expect(shown(tester), contains('NPR ••••'));
    await tapOn(tester, what);
    expect(find.textContaining('70'), findsNothing);
  });

  testWidgets('Moved takes the entry out; Undo keeps it and its receipts', (
    tester,
  ) async {
    await open(tester, await entry(tester));
    await tapOn(tester, what);
    expect(find.text('Shree Kirana Pasal · रू 70'), findsOneWidget);
    expect(find.text('Takes it out of spending. Undo is offered.'), findsOneWidget);
    expect(find.text('Shared with someone'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('sms-what-moved')));

    expect(find.byType(EntryDetailsScreen), findsNothing);
    expect(find.text('Moved, not counted'), findsOneWidget);
    expect(store.transactions, isEmpty);
    expect(store.captures.single.status, 'moved');
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect(store.transactions.single.id, 'e1');
    expect(store.captures.single.txnId, 'e1');
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect(receipts.removed, isEmpty);
  });

  testWidgets('receipts go once the Undo has gone', (tester) async {
    await open(tester, await entry(tester));
    await tapOn(tester, what);
    await tapOn(tester, find.byKey(const Key('sms-what-moved')));
    expect(receipts.removed, isEmpty);
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect(receipts.removed, ['e1']);
  });

  testWidgets('Shared opens Split, and a split entry cannot be moved', (
    tester,
  ) async {
    final txn = await entry(tester);
    await open(tester, txn);
    await tapOn(tester, what);
    await tapOn(tester, find.byKey(const Key('sms-what-shared')));
    expect(find.byKey(const Key('sms-what-shared')), findsNothing);
    expect(find.textContaining('Split'), findsWidgets);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tester.runAsync(
      () => store.splitTransaction(txn.id, const [SplitPart('Sita', 20)]),
    );
    await tapOn(tester, what);
    expect(find.text('Remove the split first'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('sms-what-moved')));
    expect(store.transactions, hasLength(1));
  });

  testWidgets('income: only Moved, out of income', (tester) async {
    await open(tester, await entry(tester, type: 'income'));
    await tapOn(tester, what);
    expect(find.text('Takes it out of income. Undo is offered.'), findsOneWidget);
    expect(find.text('Shared with someone'), findsNothing);
  });

  for (final reduce in [false, true]) {
    testWidgets('320dp, large text, dark (reduced motion $reduce)', (
      tester,
    ) async {
      await open(
        tester,
        await entry(tester),
        size: const Size(320, 700),
        brightness: Brightness.dark,
        textScale: 2,
        reduce: reduce,
      );
      await tapOn(tester, original);
      expect(shown(tester), _body);
      await tapOn(tester, what);
      expect(find.byKey(const Key('sms-what-shared')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
