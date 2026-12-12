import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/event_thread_card.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The event card's long-press menu opens where the finger is, not at the
/// header, and never under the status bar.
void main() {
  const screen = Size(400, 800);
  const statusBar = 40.0;
  const edge = 16.0;

  late ExpenseStore store;
  late String projectId;
  late ScrollController scroll;

  Future<void> pumpLong(WidgetTester tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: statusBar);
    tester.view.viewPadding = const FakeViewPadding(top: statusBar);
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    projectId = await store.addProject('Trek', 'Weekend');
    for (var i = 0; i < 14; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 100.0 + i,
        categoryId: 'food',
        date: DateTime(2026, 11, 1 + i, 12),
        note: 'Day $i',
        mode: 'cash',
        projectId: projectId,
      );
    }
    final project = store.projects.first;
    scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          builder: (context, child) => MediaQuery.removePadding(
            // The screens consume the top padding, as in the app.
            context: context,
            removeTop: true,
            child: child!,
          ),
          home: Scaffold(
            body: ListView(
              controller: scroll,
              padding: const EdgeInsets.only(top: statusBar + 20),
              children: [
                EventThreadCard(
                  store: store,
                  project: project,
                  txns: store.projectTxns(projectId).toList(),
                  expanded: true,
                  onToggle: () {},
                  showMenu: true,
                  onEdit: () {},
                  onShare: () {},
                  onDelete: () {},
                ),
                const SizedBox(height: 600),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder lastEntry() {
    final last = store.projectTxns(projectId).last;
    return find.byKey(ValueKey('event-entry-title-${last.id}'));
  }

  /// Scrolls so the last entry's centre is at [y], returns its position.
  Future<Offset> placeLast(WidgetTester tester, double y, double x) async {
    final dy = tester.getCenter(lastEntry()).dy - y;
    scroll.jumpTo(
      (scroll.offset + dy).clamp(0, scroll.position.maxScrollExtent),
    );
    await tester.pumpAndSettle();
    return Offset(x, tester.getCenter(lastEntry()).dy);
  }

  Rect panel(WidgetTester tester) => tester.getRect(find.byType(AppPopupPanel));

  testWidgets('opens below the finger, centred on it', (tester) async {
    await pumpLong(tester);
    final at = await placeLast(tester, 400, 200);
    await tester.longPressAt(at);
    await tester.pumpAndSettle();
    final p = panel(tester);
    expect(p.top, closeTo(at.dy + 8, 0.5));
    expect(p.center.dx, closeTo(at.dx, 0.5));
    final header = tester.getRect(
      find.byKey(ValueKey('event-title-$projectId')),
    );
    expect(p.top, greaterThan(header.bottom), reason: 'not at the header');
  });

  testWidgets('a press near the bottom opens above the finger', (tester) async {
    await pumpLong(tester);
    final at = await placeLast(tester, 700, 200);
    await tester.longPressAt(at);
    await tester.pumpAndSettle();
    final p = panel(tester);
    expect(p.bottom, closeTo(at.dy - 8, 0.5));
  });

  testWidgets('presses near either side stay inside the margins', (
    tester,
  ) async {
    await pumpLong(tester);
    for (final x in [4.0, screen.width - 4]) {
      final at = await placeLast(tester, 400, x);
      await tester.longPressAt(at);
      await tester.pumpAndSettle();
      final p = panel(tester);
      expect(p.left, greaterThanOrEqualTo(edge));
      expect(p.right, lessThanOrEqualTo(screen.width - edge));
      await tester.tapAt(const Offset(200, 5));
      await tester.pumpAndSettle();
      expect(find.byType(AppPopupPanel), findsNothing);
    }
  });

  testWidgets('semantics long press with the header off screen stays below '
      'the status bar', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpLong(tester);
    scroll.jumpTo(300);
    await tester.pumpAndSettle();
    final header = find.byKey(ValueKey('event-title-$projectId'));
    expect(tester.getRect(header).bottom, lessThan(statusBar));

    final node = tester.getSemantics(
      find.byKey(ValueKey('event-card-$projectId')),
    );
    tester.binding.renderViews.first.owner!.semanticsOwner!.performAction(
      node.id,
      SemanticsAction.longPress,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppPopupPanel), findsOneWidget);
    expect(panel(tester).top, greaterThanOrEqualTo(statusBar + edge));
    handle.dispose();
  });
}
