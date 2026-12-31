import 'package:expense/theme/app_icons.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/empty_state.dart';
import 'package:expense/widgets/loading_placeholder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child, {bool reduce = false}) => MaterialApp(
  theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Scaffold(body: child),
  ),
);

void main() {
  group('EmptyState', () {
    testWidgets('title, message and action', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No entries yet',
            message: 'Every entry you add is listed here.',
            actionLabel: 'Add transaction',
            onAction: () => taps++,
          ),
        ),
      );
      expect(find.text('No entries yet'), findsOneWidget);
      expect(find.text('Every entry you add is listed here.'), findsOneWidget);
      await tester.tap(find.text('Add transaction'));
      expect(taps, 1);
    });

    testWidgets('without a title it is the one-line form', (tester) async {
      await tester.pumpWidget(
        _wrap(const EmptyState(icon: Icons.add, message: 'Just a line.')),
      );
      expect(find.text('Just a line.'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
      expect(
        find.descendant(
          of: find.byType(EmptyState),
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );
    });

    testWidgets('done has a check and no button', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const EmptyState.done(
            title: 'All settled',
            message: 'Nothing to receive or pay back.',
          ),
        ),
      );
      expect(find.text('All settled'), findsOneWidget);
      expect(find.byIcon(renderIcon(Icons.check)), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);
    });
  });

  group('LoadingGate', () {
    Widget gate(bool loading, {bool reduce = false}) => _wrap(
      LoadingGate(
        loading: loading,
        placeholder: (_) => const LoadingBlock(height: 20, width: 100),
        builder: (_) => const Text('content'),
      ),
      reduce: reduce,
    );

    testWidgets('nothing at 100 ms, blocks at 250 ms', (tester) async {
      await tester.pumpWidget(gate(true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(LoadingBlock), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byType(LoadingBlock), findsOneWidget);
    });

    testWidgets('pulses, but not under reduce motion', (tester) async {
      await tester.pumpWidget(gate(true));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(gate(true, reduce: true));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(LoadingBlock), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    double contentOpacity(WidgetTester tester) => tester
        .widget<FadeTransition>(
          find.ancestor(
            of: find.text('content'),
            matching: find.byType(FadeTransition),
          ).first,
        )
        .opacity
        .value;

    testWidgets('content fades in after the placeholder showed', (
      tester,
    ) async {
      await tester.pumpWidget(gate(true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(gate(false));
      expect(contentOpacity(tester), 0);
      await tester.pump(const Duration(milliseconds: 75));
      expect(contentOpacity(tester), inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(contentOpacity(tester), 1);
    });

    testWidgets('no fade if the placeholder never appeared', (tester) async {
      await tester.pumpWidget(gate(true));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(gate(false));
      expect(contentOpacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('no fade under reduce motion', (tester) async {
      await tester.pumpWidget(gate(true, reduce: true));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(gate(false, reduce: true));
      expect(contentOpacity(tester), 1);
    });
  });

  group('EmptyStateFill', () {
    testWidgets('sliver fill centres in the remaining space with no card', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        _wrap(
          const CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: 200)),
              SliverEmptyStateFill(
                icon: Icons.add,
                title: 'Nothing',
                message: 'Shows here.',
                hPad: 20,
                bottomInset: 100,
              ),
            ],
          ),
        ),
      );
      expect(find.byType(Card), findsNothing);
      expect(find.byType(AppCard), findsNothing);
      final state = tester.getRect(find.byType(EmptyState));
      // Remaining space: below the 200 header, above the 100 inset.
      expect(state.center.dy, closeTo((200 + (800 - 100)) / 2, 1));
      expect(state.center.dx, closeTo(200, 1));
    });

    testWidgets('box fill centres above a pinned bar', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        _wrap(
          Column(
            children: const [
              Expanded(
                child: EmptyStateFill(icon: Icons.add, message: 'Shows here.'),
              ),
              SizedBox(key: Key('bar'), height: 100),
            ],
          ),
        ),
      );
      final state = tester.getRect(find.byType(EmptyState));
      final area = tester.getRect(find.byType(EmptyStateFill));
      final bar = tester.getRect(find.byKey(const Key('bar')));
      // The fill area ends where the pinned bar starts.
      expect(area.bottom, closeTo(bar.top, 0.01));
      // Centred in the space above the bar, from the rendered rects.
      expect(state.center.dy, closeTo((area.top + bar.top) / 2, 1));
      expect(state.center.dx, closeTo(area.center.dx, 1));
    });
  });

  group('History empties', () {
    Future<ExpenseStore> pump(
      WidgetTester tester, {
      VoidCallback? onAdd,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await store.load();
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: Scaffold(body: HistoryScreen(onAdd: onAdd)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets('no entries at all invites to add', (tester) async {
      var added = 0;
      await pump(tester, onAdd: () => added++);
      expect(find.text('No entries yet'), findsOneWidget);
      expect(find.text('Every entry you add is listed here.'), findsOneWidget);
      await tester.tap(find.text('Add transaction'));
      expect(added, 1);
    });

    testWidgets('filters matching nothing offer Clear filters', (
      tester,
    ) async {
      final store = await pump(tester, onAdd: () {});
      await store.addTransaction(
        type: 'expense',
        amount: 50,
        categoryId: 'food',
        date: DateTime.now(),
        note: 'Tea',
        mode: 'cash',
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'zzzzqq');
      await tester.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);
      expect(find.text('Try another period or filter.'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('No matches'), findsNothing);
    });
  });
}
