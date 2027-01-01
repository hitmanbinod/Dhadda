// Every pushed page uses the one PageTopBar: a 20sp title between back and
// (when it has actions) the last action, whose icons end on the 20dp edges.
import 'package:expense/theme/app_icons.dart';
import 'package:expense/qr_cards.dart';
import 'package:expense/screens/accounts_screen.dart';
import 'package:expense/screens/category_rules_screen.dart';
import 'package:expense/screens/edit_home_screen.dart';
import 'package:expense/screens/edit_insights_screen.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/group_expense_screen.dart';
import 'package:expense/screens/qr_card_viewer_screen.dart';
import 'package:expense/screens/qr_cards_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/screens/use_on_computer_screen.dart';
import 'package:expense/sync/lan_host.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/page_top_bar.dart';
import 'package:expense/widgets/top_bar_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const width = 400.0;
  late ExpenseStore store;
  late String groupId;
  late String expenseId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    groupId = await store.addGroup('Trip', memberNames: ['Ana']);
    expenseId = await store.addGroupExpense(
      groupId: groupId,
      title: 'Dinner',
      total: 100,
      paidByMemberId: store.groups.single.members.first.id,
      splitMethod: 'equal',
      shares: const [],
      date: DateTime(2026, 12, 3),
    );
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(width, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectOneHeader(WidgetTester tester, {required int actions}) {
    final bar = find.byType(PageTopBar);
    expect(bar, findsOneWidget);
    // Back's 24dp icon starts on the 20dp page edge, in a 48dp target.
    final back = find.descendant(
      of: bar,
      matching: find.widgetWithIcon(TopBarAction, drawnIcon(Icons.arrow_back)),
    );
    const half = TopBarTokens.actionIcon / 2;
    expect(
      tester.getCenter(back).dx,
      TopBarTokens.horizontalPadding + half,
    );
    expect(tester.getSize(back), const Size(48, 48));
    // 20sp title, one line.
    final title = tester.widget<Text>(
      find.descendant(of: bar, matching: find.byType(Text)).first,
    );
    expect(title.style?.fontSize, DesignTokens.formTitleSize);
    expect(title.maxLines, 1);
    // The bar is 56dp under the status bar.
    expect(
      tester.getSize(bar).height,
      DesignTokens.formAppBarHeight + 1, // plus the hairline row
    );
    if (actions > 0) {
      final found = find.descendant(
        of: bar,
        matching: find.byType(TopBarAction),
      );
      expect(found, findsNWidgets(actions + 1)); // and back
      // The last icon ends on the 20dp page edge, mirroring back.
      expect(
        tester.getCenter(found.last).dx,
        width - TopBarTokens.horizontalPadding - half,
      );
    }
  }

  testWidgets('Group detail: People and the menu, ending on the 20dp edge', (tester) async {
    await pump(tester, GroupDetailScreen(store: store, groupId: groupId));
    expectOneHeader(tester, actions: 2);
  });

  testWidgets('Group expense: Edit and Delete', (tester) async {
    await pump(
      tester,
      GroupExpenseScreen(
        store: store,
        groupId: groupId,
        expenseId: expenseId,
      ),
    );
    expectOneHeader(tester, actions: 2);
  });

  testWidgets('QR cards and the QR viewer: round buttons on both edges', (
    tester,
  ) async {
    const card = QrCard(id: 'q1', label: 'eSewa', holder: 'Ana');
    store.qrCards = [card];
    for (final (page, buttons) in [
      (QrCardsScreen(store: store) as Widget, 2),
      (const QrCardViewerScreen(cards: [card]), 1),
    ]) {
      await pump(tester, page);
      final circles = find.descendant(
        of: find.byType(PageTopBar),
        matching: find.byType(TopBarAction),
      );
      expect(circles, findsNWidgets(buttons));
      const edge = TopBarTokens.horizontalPadding + TopBarTokens.actionVisual / 2;
      expect(tester.getCenter(circles.first).dx, edge);
      // The drawn circle, not its 48dp target.
      final drawn = tester.getRect(
        find
            .descendant(of: circles.first, matching: find.byType(Material))
            .first,
      );
      expect(drawn.left, TopBarTokens.horizontalPadding);
      expect(drawn.size, const Size.square(TopBarTokens.actionVisual));
      if (buttons > 1) expect(tester.getCenter(circles.last).dx, width - edge);
    }
  });

  testWidgets('Settings pages share the header', (tester) async {
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await pump(tester, SettingsScreen(engine: engine));
    expectOneHeader(tester, actions: 0);
    await pump(tester, const EditHomeScreen());
    expectOneHeader(tester, actions: 1);
    await pump(tester, const EditInsightsScreen());
    expectOneHeader(tester, actions: 1);
    await pump(tester, const AccountsScreen());
    expectOneHeader(tester, actions: 1);
    await pump(tester, const CategoryRulesScreen());
    expectOneHeader(tester, actions: 1);
    final host = LanHostController();
    addTearDown(host.dispose);
    await pump(tester, UseOnComputerScreen(host: host));
    expectOneHeader(tester, actions: 0);
  });

  testWidgets('pushed pages use 20dp edges and an 8dp first gap', (
    tester,
  ) async {
    await pump(tester, const AccountsScreen());
    final bar = tester.getBottomLeft(find.byType(PageTopBar)).dy;
    final first = tester.getTopLeft(find.byType(AppCardSegment).first);
    expect(first.dx, 20);
    expect(first.dy - bar, 8);
  });
}
