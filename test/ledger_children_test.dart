// Screens Ledger opens: QR cards (header add, three-dots menu, pin and
// unpin), Add loan (tabs, disabled Save with its reason), Settle up (a
// vanished group, errors), Split bill (title) and the share fallback.
import 'package:expense/qr_cards.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/group_balances_screen.dart';
import 'package:expense/screens/qr_card_viewer_screen.dart';
import 'package:expense/screens/qr_cards_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/check_circle.dart';
import 'package:expense/widgets/share_fallback.dart';
import 'package:expense/widgets/page_dots.dart';
import 'package:expense/widgets/qr_card_face.dart';
import 'package:expense/widgets/top_bar_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Future<void> pump(WidgetTester tester, ExpenseStore store, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 1000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  QrCard card(String id, String label, {bool pinned = false, int at = 0}) =>
      QrCard(
        id: id,
        label: label,
        holder: 'Binod',
        maskedRef: '',
        imagePath: '',
        isPinned: pinned,
        createdAt: at,
      );

  group('QR cards', () {
    testWidgets('back and add match; the pinned card stands in front', (
      tester,
    ) async {
      final store = await freshStore();
      store.qrCards = [
        card('b', 'Bank', at: 3),
        card('a', 'eSewa', pinned: true, at: 2),
      ];
      await pump(tester, store, QrCardsScreen(store: store));

      final width = tester.getSize(find.byType(QrCardsScreen)).width;
      final add = tester.widget<TopBarAction>(
        find.byKey(const Key('qr-add-card')),
      );
      expect(add.raised, isTrue);
      expect(tester.getCenter(find.byTooltip('Back')).dx, 40);
      expect(
        tester.getCenter(find.byKey(const Key('qr-add-card'))).dx,
        width - 40,
      );
      final front = tester.getRect(find.byKey(const Key('qr-card-a')));
      final next = tester.getRect(find.byKey(const Key('qr-card-b')));
      expect(front.left, 20);
      expect(front.height, 196);
      expect(next.left, front.right + 12);
      expect(next.left, lessThan(width), reason: 'the next card peeks');
    });

    testWidgets('details follow the card in front; a tap copies as typed', (
      tester,
    ) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final store = await freshStore();
      store.qrCards = [
        const QrCard(
          id: 'a',
          label: 'Bank',
          holder: 'Asha Shrestha',
          maskedRef: '0110 0175 4821',
          isPinned: true,
          createdAt: 3,
        ),
        const QrCard(id: 'b', label: 'eSewa', holder: 'Asha', createdAt: 2),
        const QrCard(id: 'c', label: 'Khalti', holder: '', createdAt: 1),
      ];
      await pump(tester, store, QrCardsScreen(store: store));
      expect(find.text('•••• 4821'), findsOneWidget);

      await tester.tap(find.text('Account number'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(copied, ['0110 0175 4821']);
      expect(find.text('Account number copied'), findsOneWidget);
      await tester.tap(find.byKey(const Key('qr-account-name')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(copied.last, 'Asha Shrestha');
      expect(find.text('Account name copied'), findsOneWidget);

      Future<void> swipe() async {
        await tester.drag(find.byType(ListView), const Offset(-250, 0));
        await tester.pumpAndSettle();
      }

      await swipe();
      expect(find.text('Asha'), findsOneWidget);
      expect(find.text('Account number'), findsNothing);
      await swipe();
      expect(find.text('Account name'), findsNothing);
      expect(find.text('Account number'), findsNothing);
    });

    testWidgets('the switch pins the card in front and leaves it there', (
      tester,
    ) async {
      final store = await freshStore();
      store.qrCards = [
        card('a', 'eSewa', pinned: true, at: 2),
        card('b', 'Bank', at: 1),
      ];
      await pump(tester, store, QrCardsScreen(store: store));
      await tester.drag(find.byType(QrCardFace).first, const Offset(-250, 0));
      await tester.pumpAndSettle();
      final at = tester.getRect(find.byKey(const Key('qr-card-b')));

      await tester.ensureVisible(find.byKey(const Key('qr-card-pin')));
      await tester.tap(find.byKey(const Key('qr-card-pin')));
      await tester.pumpAndSettle();
      expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), [
        'a',
        'b',
      ]);
      expect(tester.getRect(find.byKey(const Key('qr-card-b'))).left, at.left);
      await tester.tap(find.byKey(const Key('qr-card-pin')));
      await tester.pumpAndSettle();
      expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), ['a']);
    });

    testWidgets('an open card swipes to the next, in the order of the page', (
      tester,
    ) async {
      final store = await freshStore();
      store.qrCards = [
        card('new', 'Khalti', at: 9),
        card('old', 'eSewa', pinned: true, at: 1),
        card('mid', 'Bank', pinned: true, at: 5),
      ];
      await pump(tester, store, QrCardsScreen(store: store));
      // The card in front of the page shows first.
      await tester.tap(find.byKey(const Key('qr-card-mid')));
      await tester.pumpAndSettle();
      Finder open(String name) => find.descendant(
        of: find.byType(QrCardViewerScreen),
        matching: find.text(name).hitTestable(),
      );
      int dot() => tester.widget<PageDots>(find.byType(PageDots)).active;
      expect(open('Bank'), findsOneWidget);
      expect(dot(), 0);
      for (final (i, name) in ['eSewa', 'Khalti'].indexed) {
        await tester.fling(
          find.byKey(const Key('qr-viewer-pages')),
          const Offset(-300, 0),
          1000,
        );
        await tester.pumpAndSettle();
        expect(open(name), findsOneWidget);
        expect(dot(), i + 1);
      }
    });

    testWidgets('one card alone has no dots and does not swipe', (
      tester,
    ) async {
      final store = await freshStore();
      await pump(
        tester,
        store,
        QrCardViewerScreen(cards: [card('a', 'eSewa', pinned: true)]),
      );
      expect(find.byType(PageDots), findsNothing);
      expect(
        tester
            .widget<PageView>(find.byKey(const Key('qr-viewer-pages')))
            .physics,
        isA<NeverScrollableScrollPhysics>(),
      );
    });

    testWidgets('leaving the app closes the open card', (tester) async {
      final store = await freshStore();
      store.qrCards = [card('a', 'eSewa', pinned: true)];
      await pump(tester, store, QrCardsScreen(store: store));
      await tester.tap(find.byKey(const Key('qr-card-a')));
      await tester.pumpAndSettle();
      expect(find.byType(QrCardViewerScreen), findsOneWidget);
      // The notification shade keeps it.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(QrCardViewerScreen), findsOneWidget);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.byType(QrCardViewerScreen), findsNothing);
      expect(find.byType(QrCardsScreen), findsOneWidget);
    });

    testWidgets('empty list offers Add QR card', (tester) async {
      final store = await freshStore();
      await pump(tester, store, QrCardsScreen(store: store));
      expect(find.text('No QR cards yet'), findsOneWidget);
      expect(find.text('Add QR card'), findsOneWidget);
    });

    testWidgets('the viewer names its QR image', (tester) async {
      final store = await freshStore();
      await pump(
        tester,
        store,
        QrCardViewerScreen(cards: [card('a', 'eSewa', pinned: true)]),
      );
      expect(find.bySemanticsLabel('QR code for eSewa'), findsOneWidget);
    });
  });

  group('Add loan', () {
    testWidgets('tabs Lend | Borrow; Save is off until name and amount', (
      tester,
    ) async {
      final store = await freshStore();
      await pump(tester, store, AddLoanScreen(store: store));
      expect(find.text('Lend'), findsOneWidget);
      expect(find.text('Borrow'), findsOneWidget);
      expect(find.text('Person'), findsOneWidget);
      expect(find.text('Add the person\'s name.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.text('Borrow'));
      await tester.pumpAndSettle();
      expect(find.text('Borrow money'), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(1), 'Ana');
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount above 0.'), findsOneWidget);
    });

    testWidgets('the Remind switch is named for a screen reader', (
      tester,
    ) async {
      final store = await freshStore();
      await pump(tester, store, AddLoanScreen(store: store));
      final handle = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.byKey(const Key('add-loan-remind'))),
        matchesSemantics(
          label: 'Remind me\nTo ask',
          hasToggledState: true,
          isToggled: false,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('Group screens', () {
    testWidgets('Settle up for a deleted group shows Group not found', (
      tester,
    ) async {
      final store = await freshStore();
      await pump(
        tester,
        store,
        GroupBalancesScreen(store: store, groupId: 'gone'),
      );
      expect(find.text('Group not found'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Group detail for a deleted group has a back path', (
      tester,
    ) async {
      final store = await freshStore();
      await pump(
        tester,
        store,
        GroupDetailScreen(store: store, groupId: 'gone'),
      );
      expect(find.text('Group not found'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
    });

    testWidgets('Group detail with no expenses offers Add expense', (
      tester,
    ) async {
      final store = await freshStore();
      final id = await store.addGroup('Trip', memberNames: ['Ana']);
      await pump(tester, store, GroupDetailScreen(store: store, groupId: id));
      expect(find.text('No expenses yet'), findsWidgets);
      expect(find.text('Add the first one.'), findsOneWidget);
    });

    testWidgets('Split bill: title follows how it was opened', (tester) async {
      final store = await freshStore();
      final id = await store.addGroup('Trip', memberNames: ['Ana']);
      await pump(tester, store, SplitBillScreen(store: store));
      expect(find.text('Add expense'), findsOneWidget);
      // No group given: the form asks which one.
      expect(find.byKey(const Key('split-group')), findsOneWidget);
      // Members are include/exclude checks, announced as checked.
      await tester.tap(find.byKey(const Key('split-method')));
      await tester.pumpAndSettle();
      expect(find.byType(CheckCircle), findsNWidgets(2));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await pump(tester, store, SplitBillScreen(store: store, groupId: id));
      expect(find.text('Add expense'), findsOneWidget);
      expect(find.byKey(const Key('split-group')), findsNothing);
      expect(find.text('Trip'), findsOneWidget);
    });
  });

  testWidgets('share fallback: Copy and Cancel', (tester) async {
    final store = await freshStore();
    await pump(
      tester,
      store,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                showShareFallback(context, title: 'Trip', text: 'Summary'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Copy & close'), findsNothing);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, 'Summary');
    expect(find.text('Copy'), findsNothing);
  });
}
