// The review sheet of a scan, My accounts, the counts to check and learning
// from the merchant. The channel is mocked and every message is made up.
import 'dart:async';

import 'package:expense/app_dates.dart';
import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/sync/sms_scan.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/check_circle.dart';
import 'package:expense/widgets/home_more_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _spent = 'Rs.1,200.00 debited from A/C ending 1234 at BHATBHATENI.';
const _got =
    'A/C ending 1234 credited with NPR 2,000.00 from Sita. Remarks: lunch';
const _refund = 'NPR 750.00 refunded to A/C ending 1234 from Daraz.';
const _ask =
    'NPR 1,500.00 debited from A/C ending 1234. '
    'Fund transfer to 9800000002.';
const _askNoNumber = 'NPR 900.00 debited from A/C ending 1234. ESEWA LOAD.';
const _atm =
    'NPR 5,000.00 withdrawn from ATM, A/C ending 1234. Charge NPR 10.00.';
const _otp = 'Your OTP for payment of NPR 500.00 is 123456. Do not share it.';
const _failed = 'Payment of Rs. 750 to Daraz failed. No amount was debited.';

final _start = DateTime.now().subtract(const Duration(days: 3));

class _Store extends ExpenseStore {
  bool fail = false;
  Completer<void>? gate;
  var writes = 0;

  @override
  Future<bool> saveCaptured({
    required List<Txn> entries,
    required List<CaptureRecord> records,
  }) async {
    writes++;
    await gate?.future;
    if (fail) return false;
    return super.saveCaptured(entries: entries, records: records);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('expense/sms');
  var inbox = <Map<String, Object?>>[];

  setUp(() {
    inbox = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          return call.method == 'readInbox' ? inbox : true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, null);
    setAppCalendar('ad');
  });

  var ids = 0;
  void messages(List<String> bodies, {String sender = 'TestBank'}) {
    inbox = [
      for (var i = 0; i < bodies.length; i++)
        {
          'id': 'm${ids++}',
          'sender': sender,
          'body': bodies[i],
          // Hours apart, newest first, so none looks like another.
          'date': _start
              .subtract(Duration(hours: 3 * i))
              .millisecondsSinceEpoch,
        },
    ];
  }

  Future<_Store> newStore() async {
    SharedPreferences.setMockInitialValues({});
    final s = _Store();
    await s.load();
    return s;
  }

  Widget app(
    ExpenseStore store,
    Widget home, {
    Brightness brightness = Brightness.light,
  }) => ChangeNotifierProvider<ExpenseStore>.value(
    value: store,
    child: MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), brightness),
      home: home,
    ),
  );

  Future<void> scan(
    WidgetTester tester,
    ExpenseStore store, {
    Size size = const Size(420, 1800),
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        store,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => scanSmsNow(context, store),
              child: const Text('go'),
            ),
          ),
        ),
        brightness: brightness,
      ),
    );
    await tester.tap(find.text('go'));
    // A long inbox is read on a real isolate.
    if (inbox.length > 100) {
      for (var i = 0; i < 100 && find.text('From SMS').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
    }
    await tester.pumpAndSettle();
  }

  final cta = find.byKey(const Key('sms-review-save'));
  String ctaText(WidgetTester tester) => tester
      .widget<Text>(find.descendant(of: cta, matching: find.byType(Text)))
      .data!;

  Finder rowWith(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byType(MergeSemantics),
  );
  Finder circle(String title) =>
      find.descendant(of: rowWith(title), matching: find.byType(CheckCircle));
  bool ticked(WidgetTester tester, String title) =>
      tester.widget<CheckCircle>(circle(title)).checked;

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  // First: a save looks up the documents folder, which is cached for the whole
  // run in the zone of whichever test asked first.
  group('learning', () {
    testWidgets('the rule prompt and the lookup use the merchant', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final s = await newStore();
      await s.addTransaction(
        type: 'expense',
        amount: 100,
        categoryId: 'other',
        date: DateTime(2026, 9, 1),
        note: 'weekly',
        mode: 'bank',
        merchant: 'Bhatbhateni',
      );
      await tester.pumpWidget(
        app(
          s,
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AddScreen(
                      onSaved: () {},
                      txn: s.transactions.single,
                    ),
                  ),
                ),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tapText(tester, 'go');
      await tapText(tester, 'Food');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // Saving touches the receipt folder (real IO), holds the saved check,
      // then the prompt waits for "Saved" to leave.
      final prompt = find.text('Always put "Bhatbhateni" in Food?');
      for (var i = 0; i < 20 && prompt.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }
      expect(prompt, findsOneWidget);
      await tapText(tester, 'Yes');

      await tester.pumpWidget(app(s, AddScreen(onSaved: () {})));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('merchant-field')),
        'Bhatbhateni',
      );
      await tester.pumpAndSettle();
      expect(find.text('Food?'), findsOneWidget);
    });
  });

  group('the sheet', () {
    testWidgets('sections, counts, ticks and the button', (tester) async {
      final s = await newStore();
      messages([_spent, _got, _refund, _ask, _atm, _otp, _failed]);
      await scan(tester, s);
      expect(find.text('From SMS'), findsOneWidget);
      // Ready: the payment, the money in and the charge.
      expect(find.text('3 ready · 2 to check'), findsOneWidget);
      for (final title in [
        'Ready',
        'Check first',
        'Moved between your accounts',
        'Left out',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      // Newest first, as the inbox is.
      expect(
        tester.getTopLeft(find.text('Bhatbhateni')).dy,
        lessThan(tester.getTopLeft(find.text('From Sita')).dy),
      );
      expect(ticked(tester, 'Bhatbhateni'), isTrue);
      expect(ticked(tester, 'From Sita'), isTrue);
      expect(ticked(tester, 'Bank charge'), isTrue);
      expect(ticked(tester, 'From Daraz'), isFalse);
      expect(ticked(tester, 'Cash from ATM'), isFalse);
      expect(find.textContaining('Refund · '), findsOneWidget);
      expect(find.textContaining('· Not counted'), findsOneWidget);
      expect(find.text('To 9800000002'), findsOneWidget);
      expect(
        find.textContaining('Is this account yours?'),
        findsOneWidget,
      );
      expect(circle('To 9800000002'), findsNothing);
      expect(find.text('One-time code'), findsOneWidget);
      expect(find.textContaining('123456'), findsNothing);
      expect(find.text('Payment failed'), findsOneWidget);
      expect(find.textContaining('+'), findsWidgets);
      expect(ctaText(tester), 'Add 3');
      await tapText(tester, 'Bhatbhateni');
      expect(ticked(tester, 'Bhatbhateni'), isFalse);
      expect(ctaText(tester), 'Add 2');
      await tapText(tester, 'From Sita');
      await tapText(tester, 'Bank charge');
      expect(ctaText(tester), 'Done');
    });

    testWidgets('empty sections are hidden', (tester) async {
      final s = await newStore();
      messages([_spent]);
      await scan(tester, s);
      expect(find.text('1 ready'), findsOneWidget);
      expect(find.text('Check first'), findsNothing);
      expect(find.text('Moved between your accounts'), findsNothing);
      expect(find.text('Left out'), findsNothing);
    });

    testWidgets('nothing found says so and opens nothing', (tester) async {
      final s = await newStore();
      s.smsToCheck = 2;
      await scan(tester, s);
      expect(find.text('No new bank/wallet SMS found.'), findsOneWidget);
      expect(cta, findsNothing);
      expect(s.smsToCheck, 0);
    });

    testWidgets('left out: newest 20, then how many more', (tester) async {
      final s = await newStore();
      messages([for (var i = 0; i < 34; i++) '$_failed $i']);
      await scan(tester, s, size: const Size(420, 4000));
      expect(find.text('Payment failed'), findsNWidgets(20));
      expect(find.text('and 14 more'), findsOneWidget);
      expect(ctaText(tester), 'Done');
      expect(find.text('Nothing new to add'), findsOneWidget);
    });

    testWidgets('hundreds of rows are built as they scroll in', (tester) async {
      final s = await newStore();
      messages([
        for (var i = 0; i < 300; i++)
          'Rs.${1000 + i}.00 debited from A/C ending 1234 at SHOP.',
      ]);
      await scan(tester, s, size: const Size(420, 800));
      expect(find.byType(CheckCircle).evaluate().length, lessThan(30));
      expect(ctaText(tester), 'Add 300');
    });

    testWidgets('saving: added, skipped, moved and ask rows', (tester) async {
      final s = await newStore();
      messages([_spent, _got, _refund, _ask, _atm, _otp]);
      s.smsToCheck = 9;
      await scan(tester, s);
      // Leave the charge and the income off.
      await tapText(tester, 'Bank charge');
      await tapText(tester, 'From Sita');
      await tapText(tester, 'Add 1');
      expect(cta, findsNothing);
      expect(s.transactions.single.merchant, 'Bhatbhateni');
      expect(
        s.captures.map((r) => r.status).toList()..sort(),
        ['added', 'moved', 'skipped', 'skipped', 'skipped'],
      );
      expect(find.text('Added 1 from SMS'), findsOneWidget);
      // The unanswered one stays for next time.
      expect(s.smsToCheck, 1);
      final again = await readCaptures(s);
      expect(again.ready, isEmpty);
      expect(again.moved, isEmpty);
      expect(again.check.single.askOwner, isTrue);
    });

    testWidgets('Done with nothing ticked records what was shown', (
      tester,
    ) async {
      final s = await newStore();
      messages([_refund, _atm]);
      await scan(tester, s);
      await tapText(tester, 'Bank charge');
      await tapText(tester, 'Done');
      expect(cta, findsNothing);
      expect(s.transactions, isEmpty);
      expect(
        s.captures.map((r) => r.status).toList()..sort(),
        ['moved', 'skipped', 'skipped'],
      );
      expect(find.textContaining('from SMS'), findsNothing);
      final again = await readCaptures(s);
      expect([...again.ready, ...again.check], isEmpty);
      expect(again.moved, isEmpty);
    });

    testWidgets('a ticked move is added; Undo brings the pair back', (
      tester,
    ) async {
      final s = await newStore();
      await s.rememberAccount('9800000001', mine: true);
      final at = _start.millisecondsSinceEpoch;
      inbox = [
        {
          'id': 'w',
          'sender': 'eSewa',
          'body': 'You have received NPR 1,000.00 in your wallet.',
          'date': at + 60000,
        },
        {
          'id': 'b',
          'sender': 'TestBank',
          'body':
              'NPR 1,000.00 debited from A/C ending 1234. '
              'Fund transfer to 9800000001.',
          'date': at,
        },
      ];
      await scan(tester, s);
      expect(find.text('Bank to eSewa'), findsOneWidget);
      await tapText(tester, 'Bank to eSewa');
      await tapText(tester, 'Add 1');
      expect(s.transactions.single.type, 'expense');
      expect(s.captures, hasLength(2));
      await tapText(tester, 'Undo');
      expect(s.transactions, isEmpty);
      final again = await readCaptures(s);
      expect(again.moved.single.records, hasLength(2));
      expect(again.ready, isEmpty);
    });

    testWidgets('Mine with a number is remembered and the move listed', (
      tester,
    ) async {
      final s = await newStore();
      messages([_spent, _ask]);
      await scan(tester, s);
      await tapText(tester, 'Bhatbhateni');
      await tapText(tester, 'Mine');
      expect(s.ownAccounts, ['9800000002']);
      expect(find.text('Moved between your accounts'), findsOneWidget);
      expect(find.text('Check first'), findsNothing);
      expect(ticked(tester, 'Bhatbhateni'), isFalse);
      expect(ticked(tester, 'To 9800000002'), isFalse);
    });

    testWidgets('Someone else’s makes it ready and ticked', (tester) async {
      final s = await newStore();
      messages([_spent, _ask]);
      await scan(tester, s);
      await tapText(tester, 'Someone else’s');
      expect(s.notOwnAccounts, ['9800000002']);
      expect(find.text('2 ready'), findsOneWidget);
      expect(find.text('Is this account yours?'), findsNothing);
      expect(ctaText(tester), 'Add 2');
      // Cancel keeps the answer and nothing else.
      await tapText(tester, 'Cancel');
      expect(s.notOwnAccounts, ['9800000002']);
      expect(s.captures, isEmpty);
      expect(s.transactions, isEmpty);
    });

    for (final mine in [true, false]) {
      testWidgets('no usable number, mine: $mine, holds for the sheet', (
        tester,
      ) async {
        final s = await newStore();
        messages([_askNoNumber]);
        await scan(tester, s);
        await tapText(tester, mine ? 'Mine' : 'Someone else’s');
        expect(s.ownAccounts, isEmpty);
        expect(s.notOwnAccounts, isEmpty);
        expect(find.textContaining('Is this account yours?'), findsNothing);
        expect(ctaText(tester), mine ? 'Done' : 'Add 1');
        expect(
          find.text('Moved between your accounts'),
          mine ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('a double tap adds once', (tester) async {
      final s = await newStore();
      messages([_spent]);
      await scan(tester, s);
      s.gate = Completer();
      await tester.tap(cta);
      await tester.pump();
      expect(tester.widget<FilledButton>(cta).enabled, isFalse);
      await tester.tap(cta);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(cta, findsOneWidget);
      s.gate!.complete();
      await tester.pumpAndSettle();
      expect(s.writes, 1);
      expect(s.transactions, hasLength(1));
    });

    testWidgets('a failed save keeps the sheet and says so', (tester) async {
      final s = await newStore();
      messages([_spent]);
      await scan(tester, s);
      s.fail = true;
      await tapText(tester, 'Add 1');
      expect(find.text('Could not save. Nothing was added.'), findsOneWidget);
      expect(s.transactions, isEmpty);
      expect(ticked(tester, 'Bhatbhateni'), isTrue);
      s.fail = false;
      await tapText(tester, 'Add 1');
      expect(s.transactions, hasLength(1));
      expect(cta, findsNothing);
    });

    testWidgets('Undo takes the batch back', (tester) async {
      final s = await newStore();
      messages([_spent, _got]);
      await scan(tester, s);
      await tapText(tester, 'Add 2');
      expect(s.transactions, hasLength(2));
      await tapText(tester, 'Undo');
      expect(s.transactions, isEmpty);
    });

    testWidgets('BS dates and hidden amounts', (tester) async {
      final s = await newStore();
      await s.setCalendarSystem('bs');
      await s.setHideBalance(true);
      messages([_spent, _failed]);
      await scan(tester, s);
      expect(find.textContaining(appDayShort(_start)), findsOneWidget);
      expect(find.textContaining('1,200'), findsNothing);
      expect(find.textContaining('750'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('320dp, ${scale}x, ${brightness.name}: no overflow', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final s = await newStore();
          messages([_spent, _got, _refund, _ask, _atm, _otp, _failed]);
          await scan(
            tester,
            s,
            size: const Size(320, 640),
            brightness: brightness,
          );
          expect(tester.takeException(), isNull);
          final body = find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first;
          for (var i = 0; i < 12; i++) {
            await tester.drag(body, const Offset(0, -300));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        });
      }
    }

    testWidgets('both sides end on 20dp; targets are 48dp', (tester) async {
      final s = await newStore();
      messages([_spent, _ask]);
      await scan(tester, s);
      final card = tester.getRect(rowWith('Bhatbhateni'));
      // Inside the card's 1dp outline.
      expect(card.left, 21);
      expect(420 - card.right, 21);
      expect(
        tester.getRect(find.byKey(const Key('form-sheet-cancel'))).left,
        20,
      );
      expect(420 - tester.getRect(cta).right, 20);
      expect(card.height, greaterThanOrEqualTo(48));
      for (final label in ['Mine', 'Someone else’s']) {
        final button = find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        );
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('a row reads as one checkable item', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await newStore();
      messages([_spent]);
      await scan(tester, s);
      expect(
        tester.getSemantics(rowWith('Bhatbhateni')),
        isSemantics(
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
        ),
      );
      final label = tester.getSemantics(rowWith('Bhatbhateni')).label;
      expect(label, contains('Bhatbhateni'));
      expect(label, contains('1,200'));
      handle.dispose();
    });
  });

  group('My accounts', () {
    Future<_Store> settings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 5200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final s = await newStore();
      final engine = LinkEngine(s);
      addTearDown(engine.stop);
      await tester.pumpWidget(app(s, SettingsScreen(engine: engine)));
      await tester.pumpAndSettle();
      return s;
    }

    final row = find.byKey(const Key('settings-sms-accounts'));
    Finder inRow(Finder r, String text) =>
        find.descendant(of: r, matching: find.text(text));

    testWidgets('add, reject, remove and undo', (tester) async {
      final s = await settings(tester);
      await s.rememberAccount('9800000002', mine: false);
      await tester.pumpAndSettle();
      expect(inRow(row, '0'), findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('Wallet number or bank account'), findsOneWidget);
      final field = find.byKey(const Key('sms-account-field'));
      final add = find.byKey(const Key('sms-account-add'));
      for (final bad in ['123', 'my wallet 12345']) {
        await tester.enterText(field, bad);
        await tester.tap(add);
        await tester.pumpAndSettle();
        expect(s.ownAccounts, isEmpty, reason: bad);
        expect(find.text('Enter a number with at least 4 digits.'),
            findsOneWidget);
      }
      await tester.enterText(field, '980-000 0002');
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(s.ownAccounts, ['9800000002']);
      expect(s.notOwnAccounts, isEmpty);
      expect(find.text('Enter a number with at least 4 digits.'), findsNothing);
      await tester.enterText(field, 'xxxx 1234');
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(s.ownAccounts, ['9800000002', '****1234']);
      expect(find.text('••••1234'), findsOneWidget);
      expect(inRow(row, '2'), findsOneWidget);
      // From the row's empty middle, in steps as a finger moves.
      await tester.timedDrag(
        find.byKey(const Key('sms-account-9800000002')),
        const Offset(-200, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(AppIcons.delete).last);
      await tester.pumpAndSettle();
      expect(s.ownAccounts, ['****1234']);
      expect(s.notOwnAccounts, isEmpty);
      await tester.tap(find.byKey(const Key('sms-account-undo')));
      await tester.pumpAndSettle();
      expect(s.ownAccounts, ['9800000002', '****1234']);
    });

    testWidgets('Scan SMS now says how many to check', (tester) async {
      final s = await settings(tester);
      final scanRow = find.byKey(const Key('settings-sms-scan'));
      expect(find.textContaining('to check'), findsNothing);
      s.smsToCheck = 2;
      await tester.pumpAndSettle();
      expect(inRow(scanRow, '2 to check'), findsOneWidget);
    });
  });

  group('menu', () {
    Future<void> open(WidgetTester tester, int toCheck) async {
      final s = await newStore();
      await tester.pumpWidget(
        app(
          s,
          Scaffold(
            appBar: AppBar(
              actions: [
                HomeMoreMenu(
                  toCheck: toCheck,
                  onEditHome: () {},
                  onPlan: () {},
                  onQrCards: () {},
                  onScanMessages: () {},
                  onLinkToPc: () {},
                  onSettings: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
    }

    testWidgets('Scan messages shows the count and says it', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, 2);
      expect(find.text('2'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Scan messages[,\n ]+2 to check')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('no count at zero', (tester) async {
      await open(tester, 0);
      expect(find.text('0'), findsNothing);
      expect(find.text('Scan messages'), findsOneWidget);
    });
  });
}
