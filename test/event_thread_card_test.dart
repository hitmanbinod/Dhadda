import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/icon_tokens.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/widgets/event_thread_card.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The one thread card used by History and Home. Geometry is checked in dp
/// against the card itself; no pixel-perfect fonts are needed.
void main() {
  const seed = Color(0xFF009688);

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final id = await store.addProject('Trek', 'Weekend');
    for (var i = 0; i < 3; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 100.0 * (i + 1),
        categoryId: ['travel', 'food', 'rent'][i],
        date: DateTime(2026, 11, 14 - i, 12),
        note: 'Day ${i + 1} costs',
        mode: ['cash', 'card', 'ewallet'][i],
        projectId: id,
      );
    }
    return store;
  }

  List<Txn> txnsOf(ExpenseStore store) =>
      store.projectTxns(store.projects.first.id).toList();

  Widget frame(
    ExpenseStore store,
    Project project,
    List<Txn> txns, {
    required bool expanded,
    bool showMenu = false,
    Brightness brightness = Brightness.light,
    VoidCallback? onToggle,
  }) => ChangeNotifierProvider<ExpenseStore>.value(
    value: store,
    child: MaterialApp(
      theme: AppTheme.build(seed, brightness),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 420,
            child: EventThreadCard(
              key: ValueKey('home-${project.id}'),
              store: store,
              project: project,
              txns: txns,
              expanded: expanded,
              onToggle: onToggle ?? () {},
              showMenu: showMenu,
              onEdit: () {},
              onShare: () {},
              onDelete: () {},
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> pumpCard(
    WidgetTester tester,
    ExpenseStore store,
    Project project,
    List<Txn> txns, {
    bool expanded = true,
    bool showMenu = false,
    Brightness brightness = Brightness.light,
    VoidCallback? onToggle,
  }) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      frame(
        store,
        project,
        txns,
        expanded: expanded,
        showMenu: showMenu,
        brightness: brightness,
        onToggle: onToggle,
      ),
    );
    await tester.pumpAndSettle();
  }

  DecoratedBox headerTile(WidgetTester tester, String id) => tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byKey(ValueKey('event-card-$id')),
          matching: find.byType(DecoratedBox),
        ),
      )
      .firstWhere(
        (w) =>
            (w.decoration as BoxDecoration?)?.borderRadius ==
            BorderRadius.circular(AppIconTiles.medium.radius),
      );

  EventThreadLinePainter painter(WidgetTester tester, String id) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byKey(ValueKey('event-card-$id')),
          matching: find.byType(CustomPaint),
        ),
      )
      .map((w) => w.painter)
      .whereType<EventThreadLinePainter>()
      .first;

  testWidgets('no inset panel, header band, divider, rail or chevron', (
    tester,
  ) async {
    final store = await seeded();
    final project = store.projects.first;
    await pumpCard(
      tester,
      store,
      project,
      store.projectTxns(project.id).toList(),
    );

    final card = find.byKey(ValueKey('event-card-${project.id}'));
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
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.keyboard_arrow_up)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byIcon(Icons.keyboard_arrow_down),
      ),
      findsNothing,
    );

    // Only the AppCard outline draws a line, at the app's standard radius.
    final decorated = tester.widgetList<DecoratedBox>(
      find.descendant(of: card, matching: find.byType(DecoratedBox)),
    );
    final bordered = decorated
        .where((w) => (w.decoration as BoxDecoration?)?.border != null)
        .toList();
    expect(bordered, hasLength(1));
    expect(
      (bordered.single.decoration as BoxDecoration).borderRadius,
      Radii.cardLargeRadius,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              (w.decoration as BoxDecoration?)?.borderRadius ==
                  BorderRadius.circular(16),
        ),
      ),
      findsNothing,
    );

    // AppCard's 1dp border top and bottom plus 64dp header, three 60dp
    // rows and the 8dp trailing pad.
    expect(tester.getRect(card).height, closeTo(2 + 64 + 3 * 60 + 8, 1));
  });

  testWidgets('thread strokes exist only in the gaps, never below a tile', (
    tester,
  ) async {
    final store = await seeded();
    final project = store.projects.first;
    await pumpCard(
      tester,
      store,
      project,
      store.projectTxns(project.id).toList(),
    );

    final p = painter(tester, project.id);
    expect(EventThreadLinePainter.x, 36);
    expect(p.segments, hasLength(3));
    expect(
      p.segments.first.top,
      closeTo(EventThreadLine.headerTileBottom + 4, 0.01),
    );
    expect(
      p.segments.first.bottom,
      closeTo(EventThreadLine.tileTop(0) - 4, 0.01),
    );
    for (var i = 1; i < 3; i++) {
      expect(
        p.segments[i].top,
        closeTo(EventThreadLine.tileBottom(i - 1) + 4, 0.01),
      );
      expect(
        p.segments[i].bottom,
        closeTo(EventThreadLine.tileTop(i) - 4, 0.01),
      );
      expect(p.segments[i].bottom, lessThan(EventThreadLine.tileBottom(i)));
    }
    expect(p.segments.last.bottom, lessThan(EventThreadLine.tileBottom(2)));
  });

  testWidgets('collapsed card is header only with no line', (tester) async {
    final store = await seeded();
    final project = store.projects.first;
    final txns = store.projectTxns(project.id).toList();
    await pumpCard(
      tester,
      store,
      project,
      txns,
      expanded: false,
      showMenu: true,
    );

    final card = find.byKey(ValueKey('event-card-${project.id}'));
    expect(tester.getRect(card).height, closeTo(2 + 64, 1));
    expect(
      tester
          .widgetList<CustomPaint>(
            find.descendant(of: card, matching: find.byType(CustomPaint)),
          )
          .map((w) => w.painter)
          .whereType<EventThreadLinePainter>(),
      isEmpty,
    );
    for (final t in txns) {
      expect(find.byKey(ValueKey('event-entry-title-${t.id}')), findsNothing);
    }
  });

  testWidgets('saved icon and colour drive the tile in light and dark', (
    tester,
  ) async {
    final store = await seeded();
    final icon = kIconChoices.first;
    await store.updateProject(
      store.projects.first.id,
      icon: icon.codePoint,
      color: 0xFFE91E63,
    );
    final project = store.projects.first;
    final txns = store.projectTxns(project.id).toList();

    for (final brightness in [Brightness.light, Brightness.dark]) {
      await pumpCard(tester, store, project, txns, brightness: brightness);
      final colors = AppColors.resolve(seed: seed, brightness: brightness);
      final dark = brightness == Brightness.dark;
      final tile = headerTile(tester, project.id);
      final decoration = tile.decoration as BoxDecoration;
      final glyph = tester.widget<Icon>(
        find.descendant(of: find.byWidget(tile), matching: find.byType(Icon)),
      );

      expect(glyph.icon, upgradeLegacyIcon(icon));
      expect(decoration.color, const Color(0xFFE91E63).withValues(alpha: 0.14));
      expect(
        glyph.color,
        glyphColorOnTile(
          const Color(0xFFE91E63),
          Color.alphaBlend(
            const Color(0xFFE91E63).withValues(alpha: 0.14),
            colors.card,
          ),
          brightness,
        ),
      );
      expect(
        painter(tester, project.id).color,
        Color.alphaBlend(
          const Color(0xFFE91E63).withValues(alpha: dark ? 0.35 : 0.25),
          colors.card,
        ),
      );
      expect(
        (decoration.color!.a * 255).round(),
        36,
        reason: 'the tile uses the shared 14% tint',
      );
    }
  });

  testWidgets('no saved values fall back to calendar and accent', (
    tester,
  ) async {
    final store = await seeded();
    final project = Project(
      id: 'fallback',
      name: 'No icon',
      created: 0,
      icon: 0,
      color: 0,
    );
    await pumpCard(tester, store, project, const <Txn>[]);

    final tile = headerTile(tester, project.id);
    final icon = tester.widget<Icon>(
      find.descendant(of: find.byWidget(tile), matching: find.byType(Icon)),
    );
    expect(icon.icon, Icons.calendar_month_outlined);
    final light = AppColors.resolve(seed: seed, brightness: Brightness.light);
    expect(
      icon.color,
      glyphColorOnTile(
        light.accent,
        Color.alphaBlend(light.accent.withValues(alpha: 0.14), light.card),
        Brightness.light,
      ),
    );
  });

  testWidgets('changing the colour moves tile and line, not the title', (
    tester,
  ) async {
    final store = await seeded();
    final project = store.projects.first;
    final txns = store.projectTxns(project.id).toList();

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final colors = AppColors.resolve(seed: seed, brightness: brightness);
      final fills = <Color>[];
      final lines = <Color>[];
      for (final color in [0xFFE91E63, 0xFF2962FF]) {
        await pumpCard(
          tester,
          store,
          Project(
            id: project.id,
            name: project.name,
            note: project.note,
            created: project.created,
            icon: project.icon,
            color: color,
          ),
          txns,
          brightness: brightness,
        );
        fills.add(
          (headerTile(tester, project.id).decoration as BoxDecoration).color!,
        );
        lines.add(painter(tester, project.id).color);
        expect(
          tester
              .widget<Text>(find.byKey(ValueKey('event-title-${project.id}')))
              .style
              ?.color,
          colors.textPrimary,
        );
      }
      expect(fills.first, isNot(fills.last));
      expect(lines.first, isNot(lines.last));
    }
  });

  testWidgets('Home has no dots, chevron or long-press menu', (tester) async {
    final store = await seeded();
    final project = store.projects.first;
    await pumpCard(
      tester,
      store,
      project,
      store.projectTxns(project.id).toList(),
    );

    final card = find.byKey(ValueKey('event-card-${project.id}'));
    expect(find.byTooltip('Event options'), findsNothing);
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.more_vert)),
      findsNothing,
    );
    await tester.longPress(card);
    await tester.pumpAndSettle();
    expect(find.byType(AppPopupPanel), findsNothing);

    // The header still toggles expansion through the caller.
    var expanded = false;
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          key: const Key('toggle-host'),
          theme: AppTheme.build(seed, Brightness.light),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => EventThreadCard(
                store: store,
                project: project,
                txns: store.projectTxns(project.id).toList(),
                expanded: expanded,
                onToggle: () => setState(() => expanded = !expanded),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('event-entry-title-${txnsOf(store).first.id}')),
      findsOneWidget,
    );
  });

  testWidgets('History opens its menu on long-press, with no button', (
    tester,
  ) async {
    final store = await seeded();
    final project = store.projects.first;
    await pumpCard(
      tester,
      store,
      project,
      store.projectTxns(project.id).toList(),
      showMenu: true,
    );
    expect(find.byIcon(AppIcons.moreVertical), findsNothing);
    await tester.longPress(find.byKey(ValueKey('event-title-${project.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  for (final showMenu in [true, false]) {
    testWidgets('titles share a left edge and amounts the right gutter '
        '(showMenu=$showMenu)', (tester) async {
      final store = await seeded();
      final project = store.projects.first;
      final txns = store.projectTxns(project.id).toList();
      await pumpCard(tester, store, project, txns, showMenu: showMenu);

      final cardRect = tester.getRect(
        find.byKey(ValueKey('event-card-${project.id}')),
      );
      final headerLeft = tester
          .getTopLeft(find.byKey(ValueKey('event-title-${project.id}')))
          .dx;
      final entryLeft = tester
          .getTopLeft(
            find.byKey(ValueKey('event-entry-title-${txns.first.id}')),
          )
          .dx;
      expect(entryLeft, closeTo(headerLeft, 1));
      expect(headerLeft - cardRect.left, closeTo(69, 1));

      final amount = tester.getRect(
        find.byKey(ValueKey('event-entry-amount-${txns.first.id}')),
      );
      expect(cardRect.right - amount.right, closeTo(16, 1));

      final tile = tester.getRect(
        find.byWidget(headerTile(tester, project.id)),
      );
      expect(tile.center.dx - cardRect.left, closeTo(36, 1));
    });
  }
}
