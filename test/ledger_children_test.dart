// Screens Ledger opens: QR cards (header add, three-dots menu, pin and
// unpin), Add loan (tabs, disabled Save with its reason), Settle up (a
// vanished group, errors), Split bill (title) and the share fallback.
import 'package:expense/qr_cards.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/group_settle_screen.dart';
import 'package:expense/screens/qr_card_viewer_screen.dart';
import 'package:expense/screens/qr_cards_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/check_circle.dart';
import 'package:expense/widgets/share_fallback.dart';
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
    testWidgets('Add is a header action; pinned card says Holder · Pinned', (
      tester,
    ) async {
      final store = await freshStore();
      store.qrCards = [card('a', 'eSewa', pinned: true), card('b', 'Bank')];
      await pump(tester, store, QrCardsScreen(store: store));

      expect(tester.widget(find.byKey(const Key('qr-add-card'))),
          isA<TopBarAction>());
      expect(find.text('Binod · Pinned'), findsOneWidget);
      expect(find.text('Other cards'), findsOneWidget);
      // One three-dots per card, 48dp.
      for (final id in ['a', 'b']) {
        final size = tester.getSize(find.byKey(Key('qr-menu-$id')));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('menu pins another card and unpins the pinned one', (
      tester,
    ) async {
      final store = await freshStore();
      store.qrCards = [
        card('a', 'eSewa', pinned: true, at: 2),
        card('b', 'Bank', at: 1),
      ];
      await pump(tester, store, QrCardsScreen(store: store));

      await tester.tap(find.byKey(const Key('qr-menu-b')));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await tester.tap(find.byKey(const Key('qr-card-pin')));
      await tester.pumpAndSettle();
      expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), ['b']);

      await tester.tap(find.byKey(const Key('qr-menu-b')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('qr-card-unpin')));
      await tester.pumpAndSettle();
      expect(store.qrCards.where((c) => c.isPinned), isEmpty);
      expect(find.text('Cards'), findsOneWidget);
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
        QrCardViewerScreen(card: card('a', 'eSewa', pinned: true)),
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
        GroupSettleScreen(store: store, groupId: 'gone'),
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
      expect(find.text('Split a bill'), findsOneWidget);
      // Members are include/exclude checks, announced as checked.
      expect(find.byType(CheckCircle), findsNWidgets(2));
      await pump(tester, store, SplitBillScreen(store: store, groupId: id));
      expect(find.text('Add expense'), findsOneWidget);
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
