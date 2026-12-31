// The review sheet of a scan, My accounts, the counts to check and learning
// from the merchant. The channel is mocked and every message is made up.
import 'dart:async';

import 'package:expense/app_dates.dart';
import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/tracking_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/sms_scan.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/app_list_row.dart';
import 'package:expense/widgets/check_circle.dart';
import 'package:expense/widgets/home_more_menu.dart';
import 'package:expense/widgets/tonal_pill_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pay_apps_support.dart';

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
    noPayApps();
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
    // A long inbox is read in slices, with a timer between them.
    if (inbox.length > 100) {
      for (var i = 0; i < 400 && find.text('New payments').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 1));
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

  const movedFold = 'Moved between your accounts';
  Future<void> openFolds(WidgetTester tester) async {
    for (final title in [movedFold, 'Left out']) {
      if (find.text(title).evaluate().isNotEmpty) await tapText(tester, title);
    }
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
      await tapText(tester, 'Food & Drinks');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // Saving touches the receipt folder (real IO), holds the saved check,
      // then the prompt waits for "Saved" to leave.
      final prompt = find.text('Always put "Bhatbhateni" in Food & Drinks?');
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
      expect(find.text('Food & Drinks?'), findsOneWidget);
    });
  });

  group('the sheet', () {
    testWidgets('sections, counts, ticks and the button', (tester) async {
      final s = await newStore();
      messages([_spent, _got, _refund, _ask, _atm, _otp, _failed]);
      await scan(tester, s);
      expect(find.text('New payments'), findsOneWidget);
      // Ready: the payment, the money in and the charge.
      expect(find.text('3 ready · 2 to check'), findsOneWidget);
      // The question first, then the sections, then the two folded lines.
      var above = 0.0;
      for (final title in [
        'Between your own accounts?',
        'Check first',
        'Ready',
        'Moved between your accounts',
        'Left out',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
        expect(tester.getTopLeft(find.text(title)).dy, greaterThan(above));
        above = tester.getTopLeft(find.text(title)).dy;
      }
      await openFolds(tester);
      // Newest first, as the inbox is.
      expect(
        tester.getTopLeft(find.text('Bhatbhateni')).dy,
        lessThan(tester.getTopLeft(find.text('Sita')).dy),
      );
      expect(ticked(tester, 'Bhatbhateni'), isTrue);
      expect(ticked(tester, 'Sita'), isTrue);
      expect(ticked(tester, 'Bank charge'), isTrue);
      expect(ticked(tester, 'Daraz'), isFalse);
      expect(ticked(tester, 'Cash from ATM'), isFalse);
      expect(find.text('Refund'), findsOneWidget);
      expect(find.text('Not counted'), findsOneWidget);
      expect(find.text('Other · lunch'), findsOneWidget);
      expect(find.text('From Sita'), findsNothing);
      expect(find.text('To 9800000002'), findsOneWidget);
      // One question: no "1 of 1".
      expect(find.textContaining(RegExp(r'^\d+ of \d+$')), findsNothing);
      // Signed and coloured as History; moved money has neither.
      final colors = AppColors.of(tester.element(find.text('Sita')));
      Text amount(String text) => tester.widget<Text>(
        find.descendant(of: find.byType(ListView), matching: find.text(text)),
      );
      expect(amount('+रू 2,000').style!.color, colors.moneyIn);
      expect(amount('\u2212रू 1,200').style!.color, colors.textPrimary);
      expect(amount('रू 5,000').style!.color, colors.textPrimary);
      expect(circle('To 9800000002'), findsNothing);
      expect(find.text('One-time code'), findsOneWidget);
      expect(find.textContaining('123456'), findsNothing);
      expect(find.text('Payment failed'), findsOneWidget);
      expect(find.textContaining('+'), findsWidgets);
      expect(ctaText(tester), 'Add 3');
      await tapText(tester, 'Bhatbhateni');
      expect(ticked(tester, 'Bhatbhateni'), isFalse);
      expect(ctaText(tester), 'Add 2');
      await tapText(tester, 'Sita');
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
      expect(find.text('34'), findsOneWidget);
      expect(find.text('Payment failed'), findsNothing);
      expect(find.text('and 14 more'), findsNothing);
      await tapText(tester, 'Left out');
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
      await tapText(tester, 'Sita');
      await tapText(tester, 'Add 1');
      expect(cta, findsNothing);
      expect(s.transactions.single.merchant, 'Bhatbhateni');
      expect(
        s.captures.map((r) => r.status).toList()..sort(),
        ['added', 'moved', 'skipped', 'skipped', 'skipped'],
      );
      expect(find.text('Added 1 payment'), findsOneWidget);
      // The unanswered one stays for next time.
      expect(s.smsToCheck, 1);
      final again = await readCaptures(s);
      expect(again.ready, isEmpty);
      expect(again.moved, isEmpty);
      expect(again.check.single.askOwner, isTrue);
      // The charge, the money in and the refund can still be added.
      expect(again.skipped.map((r) => r.candidate.amount).toSet(), {
        10,
        2000,
        750,
      });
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
      expect(find.textContaining(RegExp('^Added ')), findsNothing);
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
      await tapText(tester, movedFold);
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
      await tapText(tester, 'Yes');
      expect(s.ownAccounts, ['9800000002']);
      expect(find.text('Moved between your accounts'), findsOneWidget);
      expect(find.text('Between your own accounts?'), findsNothing);
      await tapText(tester, movedFold);
      expect(ticked(tester, 'Bhatbhateni'), isFalse);
      expect(ticked(tester, 'To 9800000002'), isFalse);
    });

    testWidgets('No makes it ready and ticked', (tester) async {
      final s = await newStore();
      messages([_spent, _ask]);
      await scan(tester, s);
      await tapText(tester, 'No');
      expect(s.notOwnAccounts, ['9800000002']);
      expect(find.text('2 ready'), findsOneWidget);
      expect(find.text('Between your own accounts?'), findsNothing);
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
        await tapText(tester, mine ? 'Yes' : 'No');
        expect(s.ownAccounts, isEmpty);
        expect(s.notOwnAccounts, isEmpty);
        expect(find.textContaining('Between your own'), findsNothing);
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
      await tapText(tester, 'Left out');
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
          for (final title in [movedFold, 'Left out']) {
            await tester.scrollUntilVisible(
              find.text(title),
              100,
              scrollable: body,
            );
            await Scrollable.ensureVisible(
              tester.element(find.text(title)),
              alignment: 0.3,
            );
            await tester.pumpAndSettle();
            await tapText(tester, title);
            expect(tester.takeException(), isNull);
          }
          await tester.drag(body, const Offset(0, 5000));
          await tester.pumpAndSettle();
          for (var i = 0; i < 16; i++) {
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
      final buttons = [
        for (final label in ['Yes', 'No', 'Not sure'])
          tester.getRect(
            find.ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate((w) => w is FilledButton),
            ),
          ),
      ];
      for (final b in buttons) {
        expect(b.height, greaterThanOrEqualTo(48));
      }
      // Three equal parts of the card inside its 19dp padding, 8 apart.
      expect(buttons[1].width, moreOrLessEquals(buttons[0].width));
      expect(buttons[2].width, moreOrLessEquals(buttons[0].width));
      expect(buttons[0].left, 21 + 19);
      expect(420 - buttons[2].right, moreOrLessEquals(21 + 19));
      expect(buttons[1].left - buttons[0].right, moreOrLessEquals(8));
      expect(buttons[2].left - buttons[1].right, moreOrLessEquals(8));
    });

    testWidgets('money rows are one height, long names and remarks too', (
      tester,
    ) async {
      final s = await newStore();
      final long =
          'A/C ending 1234 credited with NPR 3,000.00 from '
          'Sita Kumari Shrestha Adhikari Pradhan. '
          'Remarks: tea and snacks for all of us at the office on Friday';
      messages([_spent, long, _got, _refund, _atm]);
      await scan(tester, s);
      await openFolds(tester);
      final rows = find.byWidgetPredicate(
        (w) => w is AppListRow && w.amount.isNotEmpty,
      );
      expect(rows, findsNWidgets(6));
      final heights = {
        for (var i = 0; i < 6; i++) tester.getSize(rows.at(i)).height,
      };
      expect(heights, hasLength(1));
    });

    testWidgets('one question at a time, counted', (tester) async {
      final s = await newStore();
      messages([_ask, _askNoNumber]);
      await scan(tester, s);
      expect(find.text('1 of 2'), findsOneWidget);
      expect(find.text('Yes'), findsOneWidget);
      // The newest first; the other waits its turn.
      expect(find.text('To 9800000002'), findsOneWidget);
      expect(find.textContaining('ESEWA LOAD'), findsNothing);
      await tapText(tester, 'No');
      expect(find.text('2 of 2'), findsOneWidget);
      expect(find.textContaining('ESEWA LOAD'), findsOneWidget);
      await tapText(tester, 'No');
      expect(find.text('Between your own accounts?'), findsNothing);
      expect(ctaText(tester), 'Add 2');
    });

    testWidgets('folds start closed, toggle and say so', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await newStore();
      messages([_spent, _atm, _failed]);
      await scan(tester, s);
      for (final (title, inside) in [
        (movedFold, 'Cash from ATM'),
        ('Left out', 'Payment failed'),
      ]) {
        final fold = find.ancestor(
          of: find.text(title),
          matching: find.byType(MergeSemantics),
        );
        expect(tester.getSize(fold).height, greaterThanOrEqualTo(48));
        expect(find.text(inside), findsNothing);
        expect(
          tester.getSemantics(fold),
          isSemantics(
            isButton: true,
            hasExpandedState: true,
            isExpanded: false,
          ),
        );
        await tapText(tester, title);
        expect(find.text(inside), findsOneWidget);
        expect(tester.getSemantics(fold), isSemantics(isExpanded: true));
        await tapText(tester, title);
        expect(find.text(inside), findsNothing);
      }
      handle.dispose();
    });

    testWidgets('what was left out can be ticked, added once and undone', (
      tester,
    ) async {
      final s = await newStore();
      messages([_spent]);
      await scan(tester, s);
      await tapText(tester, 'Bhatbhateni');
      await tapText(tester, 'Done');
      expect(s.captures.single.status, 'skipped');
      // Auto neither adds nor counts it.
      await s.setSmsMode('auto');
      await s.setSmsAutoSince(0);
      await s.setSmsAutoSince(
        _start.subtract(const Duration(days: 2)).millisecondsSinceEpoch,
      );
      expect(await runAutoCapture(s, trusted: (_) => true), isEmpty);
      expect(s.smsToCheck, 0);

      // Nothing new, but the sheet still opens for it.
      await tapText(tester, 'go');
      expect(find.text('Nothing new to add'), findsOneWidget);
      expect(ctaText(tester), 'Done');
      await tapText(tester, 'Left out');
      expect(find.text('You left this out'), findsOneWidget);
      expect(ticked(tester, 'Bhatbhateni'), isFalse);
      // Left unticked, nothing is written for it.
      await tapText(tester, 'Done');
      expect(s.captures.single.status, 'skipped');
      expect(s.transactions, isEmpty);

      await tapText(tester, 'go');
      await tapText(tester, 'Left out');
      await tapText(tester, 'Bhatbhateni');
      await tapText(tester, 'Add 1');
      expect(s.transactions, hasLength(1));
      expect(s.captures.single.status, 'added');
      expect(s.captures.single.txnId, s.transactions.single.id);
      final added = await readCaptures(s);
      expect([...added.ready, ...added.check, ...added.skipped], isEmpty);

      await tapText(tester, 'Undo');
      expect(s.transactions, isEmpty);
      expect(s.captures.single.status, 'held');
      final again = await readCaptures(s);
      expect(again.ready, hasLength(1));
      expect(again.skipped, isEmpty);
    });

    for (final answer in ['error', 'null']) {
      testWidgets('a failed read ($answer) says so and can be retried', (
        tester,
      ) async {
        var broken = true;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, (call) async {
              if (call.method != 'readInbox') return true;
              if (!broken) return inbox;
              if (answer == 'error') throw PlatformException(code: 'SMS');
              return null;
            });
        final s = await newStore();
        s.smsToCheck = 2;
        messages([_spent]);
        await scan(tester, s);
        expect(find.text('Could not read your messages.'), findsOneWidget);
        expect(find.byIcon(AppIcons.sms), findsOneWidget);
        expect(find.text('No new bank/wallet SMS found.'), findsNothing);
        expect(cta, findsNothing);
        expect(s.smsToCheck, 2);
        broken = false;
        await tapText(tester, 'Try again');
        expect(find.text('New payments'), findsOneWidget);
        expect(find.text('Could not read your messages.'), findsNothing);
      });
    }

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
      // What TalkBack is given: the row's parts merged.
      final label = tester
          .getSemantics(rowWith('Bhatbhateni'))
          .getSemanticsData()
          .label;
      expect(label, contains('Bhatbhateni'));
      expect(label, contains('1,200'));
      expect(label, contains(appDayShort(_start)));
      handle.dispose();
    });
  });

  group('the question', () {
    testWidgets('weekday, time and the message, digits masked when hidden', (
      tester,
    ) async {
      final s = await newStore();
      await s.setHideBalance(true);
      messages([_askNoNumber]);
      await scan(tester, s);
      final time = TimeOfDay.fromDateTime(_start).format(
        tester.element(find.text('Not sure')),
      );
      expect(
        find.textContaining(', $time'),
        findsOneWidget,
        reason: 'weekday and time',
      );
      final quote = find.descendant(
        of: find.byKey(const Key('sms-ask-quote')),
        matching: find.byType(Text),
      );
      final text = tester.widget<Text>(quote);
      expect(text.maxLines, 3);
      expect(text.data, contains('ESEWA LOAD'));
      expect(text.data, isNot(contains('900')));
      expect(text.data, isNot(contains('1234')));
    });

    testWidgets('Not sure goes to Left out, is not asked again, can be added', (
      tester,
    ) async {
      final s = await newStore();
      s.smsToCheck = 3;
      messages([_ask]);
      await scan(tester, s);
      await tapText(tester, 'Not sure');
      expect(s.ownAccounts, isEmpty);
      expect(s.notOwnAccounts, isEmpty);
      expect(find.text('Between your own accounts?'), findsNothing);
      expect(find.text('Nothing new to add'), findsOneWidget);
      await tapText(tester, 'Done');
      expect(s.captures.single.status, 'skipped');
      expect(s.smsToCheck, 0);
      expect(s.transactions, isEmpty);

      await tapText(tester, 'go');
      expect(find.text('Between your own accounts?'), findsNothing);
      await tapText(tester, 'Left out');
      await tapText(tester, 'You left this out');
      await tapText(tester, 'Add 1');
      expect(s.transactions, hasLength(1));
    });

    testWidgets('Select all ticks and unticks Ready only', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await newStore();
      messages([_spent, _got, _refund, _atm]);
      await scan(tester, s);
      await openFolds(tester);
      final all = find.byKey(const Key('sms-select-all'));
      expect(tester.getSize(all).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(all).width, greaterThanOrEqualTo(48));
      expect(420 - tester.getRect(all).right, 20);
      expect(find.byTooltip('Unselect all'), findsOneWidget);
      await tester.tap(all);
      await tester.pumpAndSettle();
      for (final title in ['Bhatbhateni', 'Sita', 'Bank charge']) {
        expect(ticked(tester, title), isFalse, reason: title);
      }
      expect(ctaText(tester), 'Done');
      await tapText(tester, 'Daraz');
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(ticked(tester, 'Bhatbhateni'), isTrue);
      expect(ticked(tester, 'Sita'), isTrue);
      // Check first and Moved are left as they were.
      expect(ticked(tester, 'Daraz'), isTrue);
      expect(ticked(tester, 'Cash from ATM'), isFalse);
      handle.dispose();
    });

    testWidgets('the Ready heading is as tall as Check first', (tester) async {
      final s = await newStore();
      messages([_spent, _refund]);
      await scan(tester, s);
      double below(String title, String row) =>
          tester.getTopLeft(rowWith(row)).dy -
          tester.getCenter(find.text(title)).dy;
      expect(
        below('Ready', 'Bhatbhateni'),
        moreOrLessEquals(below('Check first', 'Daraz'), epsilon: 1),
      );
    });
  });

  group('app payments', () {
    const paid = 'You have transferred Rs. 320.0 to Hari Thapa';
    // No word of direction Dhadda knows.
    const unknown = 'Tranzakcio NPR 1280, Kafe Atina 55667788';

    FakePhone phone() => twoApps()
      ..notice('paid', paid, date: _start)
      ..notice(
        'ask',
        unknown,
        package: 'com.example.bank',
        label: 'Eurobank',
        date: _start.subtract(const Duration(hours: 3)),
      );

    Future<void> pick(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    String wayId(WidgetTester tester) {
      final key =
          tester
                  .widgetList(find.byType(TonalPillButton))
                  .map((w) => w.key)
                  .whereType<ValueKey<String>>()
                  .firstWhere((k) => k.value.startsWith('way-spent-'))
              .value;
      return key.substring('way-spent-'.length);
    }

    testWidgets('spent or received: asked, then added and dropped', (
      tester,
    ) async {
      final s = await newStore();
      final p = phone();
      await scan(tester, s);
      expect(find.text('New payments'), findsOneWidget);
      expect(find.text('Spent or received?'), findsOneWidget);
      expect(find.text('1 ready · 1 to check'), findsOneWidget);
      expect(find.text('Other · eSewa'), findsOneWidget);
      expect(ctaText(tester), 'Add 1');
      final id = wayId(tester);
      final quote = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(Key('way-quote-$id')),
              matching: find.byType(Text),
            ),
          )
          .data!;
      expect(quote, contains('Kafe Atina'));
      expect(quote, isNot(contains('55667788')));
      await pick(tester, 'way-spent-$id');
      expect(find.text('Spent or received?'), findsNothing);
      expect(ctaText(tester), 'Add 2');
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(s.transactions.map((t) => t.type), ['expense', 'expense']);
      expect(find.text('Added 2 payments'), findsOneWidget);
      // Kept while Undo is offered.
      expect(p.dropped, isEmpty);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(p.dropped, unorderedEquals(['paid', 'ask']));
    });

    testWidgets('Undo keeps their words, to be checked again', (tester) async {
      final s = await newStore();
      final p = phone();
      await scan(tester, s);
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.text('Added 1 payment'), findsOneWidget);
      await tapText(tester, 'Undo');
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(s.transactions, isEmpty);
      expect(p.left, ['paid', 'ask']);
      await tapText(tester, 'go');
      expect(find.text('1 ready · 1 to check'), findsOneWidget);
    });

    testWidgets('an unanswered one stays; a failed one goes', (tester) async {
      final s = await newStore();
      final p = phone()
        ..notice(
          'failed',
          'Your payment of Rs 500 has failed',
          date: _start,
        );
      await scan(tester, s);
      await tapText(tester, 'Hari Thapa');
      await tapText(tester, 'Done');
      expect(p.dropped, unorderedEquals(['paid', 'failed']));
      expect(p.left, ['ask']);
      expect(s.smsToCheck, 1);
      expect(s.captures.single.status, 'skipped');
    });

    testWidgets('Cancel drops nothing', (tester) async {
      final s = await newStore();
      final p = phone();
      await scan(tester, s);
      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(p.dropped, isEmpty);
    });

    testWidgets('Not sure is recorded; tapped later it is asked first', (
      tester,
    ) async {
      final s = await newStore();
      final p = phone();
      await scan(tester, s);
      final id = wayId(tester);
      await pick(tester, 'way-unsure-$id');
      expect(find.text('Spent or received?'), findsNothing);
      expect(ctaText(tester), 'Add 1');
      await tapText(tester, 'Left out');
      expect(find.text('You left this out'), findsOneWidget);
      await tapText(tester, 'You left this out');
      // Not counted until the direction is known.
      expect(ctaText(tester), 'Add 1');
      await pick(tester, 'way-received-$id');
      expect(ctaText(tester), 'Add 2');
      await pick(tester, 'sms-row-$id');
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(s.transactions, hasLength(1));
      expect(
        s.captures.map((r) => r.status),
        unorderedEquals(['added', 'skipped']),
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(p.left, isEmpty);
    });

    testWidgets('the icon picks the category, also from TalkBack', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final s = await newStore();
      twoApps().notice('paid', paid, date: _start);
      await scan(tester, s);
      final icon = find.byWidgetPredicate(
        (w) => '${w.key}'.contains('sms-category-'),
      );
      expect(tester.getSize(icon), const Size(48, 48));
      expect(
        tester.getSemantics(rowWith('Hari Thapa')),
        isSemantics(
          hasCheckedState: true,
          customActions: [
            const CustomSemanticsAction(label: 'Choose category'),
          ],
        ),
      );
      await tester.tap(icon);
      await tester.pumpAndSettle();
      expect(find.text('Choose category'), findsOneWidget);
      await pick(tester, 'category-food');
      // The row stays ticked.
      expect(ticked(tester, 'Hari Thapa'), isTrue);
      expect(find.text('Food & Drinks · eSewa'), findsOneWidget);
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(s.transactions.single.categoryId, 'food');
      handle.dispose();
    });
  });

  group('My accounts', () {
    Future<_Store> settings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 5200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final s = await newStore();
      await tester.pumpWidget(app(s, const TrackingScreen()));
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

    testWidgets('Check payments says how many to check', (tester) async {
      final s = await settings(tester);
      final scanRow = find.byKey(const Key('settings-sms-scan'));
      expect(find.textContaining('to check'), findsNothing);
      s.smsToCheck = 2;
      await tester.pumpAndSettle();
      expect(inRow(scanRow, '2 to check'), findsOneWidget);
      expect(inRow(scanRow, 'Check payments'), findsOneWidget);
      expect(
        find.descendant(of: scanRow, matching: find.byIcon(renderIcon(AppIcons.checklist))),
        findsOneWidget,
      );
    });

    testWidgets('Auto asks for access, and says when it is gone', (
      tester,
    ) async {
      var granted = false;
      var allow = false;
      final asked = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
            asked.add(call.method);
            if (call.method == 'hasPermission') return granted;
            if (call.method == 'ensurePermission') return granted = allow;
            return null;
          });
      final s = await settings(tester);
      final auto = find.byKey(const Key('settings-sms-auto'));
      final note = find.text('Needs permission');

      // Dhadda explains first; only Continue reaches Android's question.
      Future<void> goOn() async {
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sms-consent-continue')));
        await tester.pumpAndSettle();
      }

      // Refused: stays on Manual, with a way to the system settings.
      await tester.tap(auto);
      await goOn();
      expect(s.smsMode, 'manual');
      expect(note, findsNothing);
      expect(
        find.text('SMS permission needed - enable it to scan texts.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(asked, contains('openSettings'));

      allow = true;
      await tester.tap(auto);
      await goOn();
      expect(s.smsMode, 'auto');
      expect(note, findsNothing);

      // Taken away later: seen on the way back into the app.
      granted = allow = false;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(s.smsMode, 'auto');
      expect(
        tester.widget<Text>(note).style!.color,
        AppColors.of(tester.element(note)).expense,
      );

      allow = true;
      await tester.tap(find.text('SMS import'));
      await goOn();
      expect(note, findsNothing);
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

    testWidgets('Check payments shows the count and says it', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, 2);
      expect(find.text('2'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Check payments[,\n ]+2 to check')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('no count at zero', (tester) async {
      await open(tester, 0);
      expect(find.text('0'), findsNothing);
      expect(find.text('Check payments'), findsOneWidget);
    });
  });
}
