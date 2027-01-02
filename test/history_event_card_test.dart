import 'package:expense/format.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/icon_tokens.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/amount_text.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/report/event_report.dart';
import 'package:expense/report/report_render.dart';
import 'package:expense/report/share_report_sheet.dart';
import 'package:expense/widgets/event_thread_card.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:expense/widgets/app_card.dart';

import 'package:expense/theme/shape.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// History event cards: one grid, a long-press menu, one delete dialog.
/// Geometry is checked in dp against the card and the header icon itself.

void main() {
  Future<(ExpenseStore, Project, List<Txn>)> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, 14, 12);
    final id = await store.addProject('Trek', 'Annapurna');
    await store.addTransaction(
      type: 'expense',
      amount: 6800,
      categoryId: 'travel',
      date: day,
      note: '6 person stay package',
      mode: 'cash',
      projectId: id,
    );
    await store.addTransaction(
      type: 'expense',
      amount: 4270,
      categoryId: 'food',
      date: day.subtract(const Duration(days: 1)),
      note: 'Minmart Groceries',
      mode: 'card',
      projectId: id,
    );
    final project = store.projectOf(id);
    final txns = store.projectTxns(id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return (store, project, txns);
  }

  Widget shell(
    ExpenseStore store, {
    Brightness brightness = Brightness.light,
  }) => ChangeNotifierProvider<ExpenseStore>.value(
    value: store,
    child: MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), brightness),
      home: const Scaffold(body: HistoryScreen()),
    ),
  );

  Future<void> pumpHistory(
    WidgetTester tester,
    ExpenseStore store, {
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(shell(store, brightness: brightness));
    await tester.pumpAndSettle();
  }

  /// One card surface, no inset panel: only the AppCard outline may draw a
  /// border, and no inner surface may use the old 12dp panel radius.
  CardDecoration cardSurface(WidgetTester tester, String projectId) {
    final card = find.byKey(ValueKey('event-card-$projectId'));
    final decorated = tester.widgetList<DecoratedBox>(
      find.descendant(of: card, matching: find.byType(DecoratedBox)),
    );
    final surface = decorated
        .map((w) => w.decoration)
        .whereType<CardDecoration>()
        .single;
    expect(surface.radius, AppShape.of(tester.element(card)).panelRadius);
    for (final d in decorated) {
      final decoration = d.decoration;
      if (decoration is! BoxDecoration) continue;
      expect(decoration.border, isNull);
      expect(decoration.borderRadius, isNot(Radii.cardRadius));
    }
    expect(
      find.descendant(of: card, matching: find.byType(Divider)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(VerticalDivider)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(Opacity)),
      findsNothing,
    );
    return surface;
  }

  EventThreadLinePainter threadPainter(WidgetTester tester, String projectId) =>
      tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byKey(ValueKey('event-card-$projectId')),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<EventThreadLinePainter>()
          .first;

  testWidgets('header has no chevron or three-dot, only the total', (
    tester,
  ) async {
    final (store, project, _) = await seeded();
    await pumpHistory(tester, store);
    final card = find.byKey(ValueKey('event-card-${project.id}'));
    expect(card, findsOneWidget);
    final chevrons = find.descendant(
      of: card,
      matching: find.byIcon(drawnIcon(Icons.keyboard_arrow_up)),
    );
    expect(chevrons, findsNothing);
    expect(
      find.descendant(
        of: card,
        matching: find.byIcon(drawnIcon(Icons.keyboard_arrow_down)),
      ),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byIcon(AppIcons.moreVertical)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byKey(ValueKey('event-total-${project.id}')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('menu order, error colour, and no expansion on tap', (
    tester,
  ) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    final press = tester.getCenter(
      find.byKey(ValueKey('event-title-${project.id}')),
    );
    await tester.longPress(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    final editY = tester.getCenter(find.text('Edit')).dy;
    final shareY = tester.getCenter(find.text('Share')).dy;
    final deleteY = tester.getCenter(find.text('Delete')).dy;
    expect(editY, lessThan(shareY));
    expect(shareY, lessThan(deleteY));

    final expectedError = AppColors.resolve(
      seed: const Color(0xFF009688),
      brightness: Brightness.light,
    ).expense;
    expect(
      tester.widget<Text>(find.text('Delete')).style?.color,
      expectedError,
    );

    // Anchored 8dp below or above the finger, never under the nav bar,
    // and at least 16dp from both screen edges.
    final panelRect = tester.getRect(find.byType(AppPopupPanel));
    expect(
      (panelRect.top - press.dy - 8).abs() < 1.5 ||
          (press.dy - panelRect.bottom - 8).abs() < 1.5,
      isTrue,
    );
    expect(panelRect.left, greaterThanOrEqualTo(16));
    expect(
      tester.view.physicalSize.width - panelRect.right,
      greaterThanOrEqualTo(16),
    );

    // Opening the menu never collapses the expanded card.
    expect(
      find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
      findsOneWidget,
    );
  });

  testWidgets('amount and title share one grid with the header', (
    tester,
  ) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    final cardRect = tester.getRect(
      find.byKey(ValueKey('event-card-${project.id}')),
    );
    final totalRect = tester.getRect(
      find.byKey(ValueKey('event-total-${project.id}')),
    );
    final amountRect = tester.getRect(
      find.byKey(ValueKey('event-entry-amount-${txns.first.id}')),
    );
    expect(amountRect.right, closeTo(totalRect.right, 1));
    expect(cardRect.right - amountRect.right, closeTo(20, 1));

    final headerTitleLeft = tester
        .getTopLeft(find.byKey(ValueKey('event-title-${project.id}')))
        .dx;
    final entryTitleLeft = tester
        .getTopLeft(find.byKey(ValueKey('event-entry-title-${txns.first.id}')))
        .dx;
    expect(entryTitleLeft, closeTo(headerTitleLeft, 1));
    expect(headerTitleLeft - cardRect.left, closeTo(72, 1));
  });

  testWidgets('event card has no dividers or connector lines', (tester) async {
    final (store, project, _) = await seeded();
    await pumpHistory(tester, store);
    final card = find.byKey(ValueKey('event-card-${project.id}'));
    expect(
      find.descendant(of: card, matching: find.byType(Divider)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(VerticalDivider)),
      findsNothing,
    );
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('chip label is painted once, opaque, $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          home: Scaffold(
            body: Row(
              children: const [
                AppFilterChip(label: 'Expense', active: true),
                AppFilterChip(label: 'Income'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final active = tester.widget<Text>(find.text('Expense'));
      final inactive = tester.widget<Text>(find.text('Income'));
      for (final text in [active, inactive]) {
        expect(text.style?.color, isNotNull);
        expect((text.style!.color!.a * 255).round(), 255);
        expect(text.style!.shadows ?? const <Shadow>[], isEmpty);
      }
      expect(active.style?.fontWeight, FontWeight.w500);
      expect(inactive.style?.fontWeight, FontWeight.w500);
      expect(find.text('Expense'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);
    });
  }

  testWidgets('delete asks first; Cancel keeps the event', (tester) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    await tester.longPress(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete event'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.projects.any((p) => p.id == project.id), isTrue);
    expect(find.byKey(ValueKey('event-card-${project.id}')), findsOneWidget);
    expect(
      find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
      findsOneWidget,
    );
  });

  testWidgets('open pill menu paints one chip label, no hidden copy', (
    tester,
  ) async {
    final (store, _, _) = await seeded();
    await pumpHistory(tester, store);

    final before = find.byType(AppFilterChip).evaluate().length;
    await tester.tap(find.text('Type'));
    await tester.pumpAndSettle();

    // No second (bright overlay) chip is mounted while the menu is open.
    expect(find.byType(AppFilterChip), findsNWidgets(before));
    final chips = find.byType(AppFilterChip);
    for (final chip in chips.evaluate()) {
      expect(
        find.descendant(
          of: find.byWidget(chip.widget),
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );
    }
    for (final ancestor
        in find
            .ancestor(of: chips, matching: find.byType(Visibility))
            .evaluate()) {
      expect(
        (ancestor.widget as Visibility).visible,
        isTrue,
        reason: 'a hidden chip would ghost behind the menu',
      );
    }
    expect(
      find.ancestor(of: chips, matching: find.byType(Opacity)),
      findsNothing,
    );
  });

  testWidgets('header toggles entries; share renders an image', (tester) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    await tester.tap(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
      findsNothing,
    );
    await tester.tap(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
      findsOneWidget,
    );

    final png = await tester.runAsync(
      () => ReportRenderer(view: tester.view, theme: reportTheme(store)).png(
        eventReport(
          store,
          project,
          a4: false,
          received: const Color(0xFF00AA00),
        ),
      ),
    );
    expect(png, isNotNull);
    expect(png!.length, greaterThan(1000));
    expect(png.sublist(0, 4), <int>[0x89, 0x50, 0x4E, 0x47]);
  });

  testWidgets('long-press carries an Event options hint, no pencil button', (
    tester,
  ) async {
    final (store, project, _) = await seeded();
    await pumpHistory(tester, store);
    final card = find.byKey(ValueKey('event-card-${project.id}'));

    final handle = tester.ensureSemantics();
    final hinted = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.hintOverrides?.onLongPressHint == 'Event options',
    );
    expect(hinted, findsOneWidget);
    handle.dispose();
    expect(
      find.descendant(of: card, matching: find.byIcon(drawnIcon(Icons.edit_outlined))),
      findsNothing,
    );
  });

  testWidgets('menu rows use the shared row and the error colour on Delete', (
    tester,
  ) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    await tester.longPress(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();

    final rows = tester.widgetList<PopupMenuRow>(find.byType(PopupMenuRow));
    expect(rows.map((r) => r.label), ['Edit', 'Share', 'Delete']);
    expect(rows.map((r) => r.icon), [
      AppIcons.edit,
      AppIcons.share,
      AppIcons.delete,
    ]);
    expect(rows.every((r) => !r.selected), isTrue);
    expect(
      tester.getRect(find.byType(PopupMenuRow).first).height,
      closeTo(PopupMenuRow.height, 1),
    );
    expect(
      tester.getRect(find.byType(AppPopupPanel)).width,
      greaterThanOrEqualTo(AppPopupPanel.minWidth),
    );

    final expectedError = AppColors.resolve(
      seed: const Color(0xFF009688),
      brightness: Brightness.light,
    ).expense;
    expect(rows.last.color, expectedError);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byType(AppPopupPanel),
              matching: find.byIcon(drawnIcon(Icons.delete_outline)),
            ),
          )
          .color,
      expectedError,
    );

    // Opening the menu never expands/collapses the card either.
    expect(
      find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
      findsOneWidget,
    );
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('one text size and weight for the event and its entries, opaque, ${brightness.name}', (
      tester,
    ) async {
      final (store, project, txns) = await seeded();
      await pumpHistory(tester, store, brightness: brightness);

      final header = tester.widget<Text>(
        find.byKey(ValueKey('event-title-${project.id}')),
      );
      final entry = tester.widget<Text>(
        find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
      );
      final amountKey = ValueKey('event-entry-amount-${txns.first.id}');
      final amount = tester.widget<AmountText>(find.byKey(amountKey));
      final amountText = tester.widget<Text>(
        find.descendant(of: find.byKey(amountKey), matching: find.byType(Text)),
      );

      for (final style in [header.style, entry.style, amount.style]) {
        expect(style?.fontSize, 16);
        expect(style?.fontWeight, FontWeight.w500);
      }
      expect(header.style?.letterSpacing, isNull);

      for (final style in [header.style, entry.style, amountText.style]) {
        expect(style?.color, isNotNull);
        expect((style!.color!.a * 255).round(), 255);
        expect(style.shadows ?? const <Shadow>[], isEmpty);
      }
    });
  }

  testWidgets('light tile and thread are solid tints of the card', (
    tester,
  ) async {
    final (store, project, _) = await seeded();
    await pumpHistory(tester, store);

    final surface = cardSurface(tester, project.id);
    final colors = AppColors.resolve(
      seed: const Color(0xFF009688),
      brightness: Brightness.light,
    );
    expect(surface.fill, colors.card);

    final tile = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byKey(ValueKey('event-card-${project.id}')),
            matching: find.byType(DecoratedBox),
          ),
        )
        .firstWhere(
          (w) =>
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).borderRadius ==
                  BorderRadius.circular(AppIconTiles.medium.radius),
        );
    expect(
      (tile.decoration as BoxDecoration).color,
      colors.accent.withValues(alpha: 0.14),
    );
    expect(
      threadPainter(tester, project.id).color,
      Color.alphaBlend(colors.accent.withValues(alpha: 0.45), colors.card),
    );
    expect(((tile.decoration as BoxDecoration).color!.a * 255).round(), 36);
  });

  testWidgets('dark tile and thread are solid tints of the card', (
    tester,
  ) async {
    final (store, project, _) = await seeded();
    await pumpHistory(tester, store, brightness: Brightness.dark);

    final colors = AppColors.resolve(
      seed: const Color(0xFF009688),
      brightness: Brightness.dark,
    );
    final tile = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byKey(ValueKey('event-card-${project.id}')),
            matching: find.byType(DecoratedBox),
          ),
        )
        .firstWhere(
          (w) =>
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).borderRadius ==
                  BorderRadius.circular(AppIconTiles.medium.radius),
        );
    expect(
      (tile.decoration as BoxDecoration).color,
      colors.accent.withValues(alpha: 0.14),
    );
    expect(
      threadPainter(tester, project.id).color,
      Color.alphaBlend(colors.accent.withValues(alpha: 0.45), colors.card),
    );
  });

  testWidgets('long-press opens the same menu', (tester) async {
    final (store, project, _) = await seeded();
    await pumpHistory(tester, store);

    await tester.longPress(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(AppPopupPanel), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('confirming Delete keeps the entries, untagged', (tester) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    await tester.longPress(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete event'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(store.projects.any((p) => p.id == project.id), isFalse);
    for (final t in txns) {
      final kept = store.transactions.where((x) => x.id == t.id).toList();
      expect(kept, hasLength(1));
      expect(kept.single.projectId, isEmpty);
    }
  });

  testWidgets('event total lands on the amount grid, open and closed', (
    tester,
  ) async {
    final (store, project, txns) = await seeded();
    await pumpHistory(tester, store);

    final card = find.byKey(ValueKey('event-card-${project.id}'));
    final total = find.byKey(ValueKey('event-total-${project.id}'));
    Rect cardRect() => tester.getRect(card);

    final amountRect = tester.getRect(
      find.byKey(ValueKey('event-entry-amount-${txns.first.id}')),
    );
    expect(cardRect().right - tester.getRect(total).right, closeTo(20, 1));
    expect(tester.getRect(total).right, closeTo(amountRect.right, 1));

    // The total is what the entries spent, and the subtitle has the span.
    final spent = txns.fold(0.0, (s, t) => t.isExpense ? s + t.amount : s);
    expect(find.text('\u2212${money(spent)}'), findsWidgets);
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('event-subtitle-${project.id}')))
          .data,
      contains('${txns.length} entries'),
    );

    // Collapsed: the entries are gone but the header grid does not move.
    await tester.tap(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('event-entry-amount-${txns.first.id}')),
      findsNothing,
    );
    expect(cardRect().right - tester.getRect(total).right, closeTo(20, 1));
  });
}
