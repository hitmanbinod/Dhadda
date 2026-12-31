// Section 1: popup/menu cards hug their widest row while every row keeps a
// common left edge for its icon and its label. No row is horizontally centred.
import 'dart:math' as math;

import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _screen = Size(360, 740);
const _edge = 20.0;
const _icon = 22.0;
const _gap = 12.0;
const _tick = 20.0;
const _rowPad = 12.0;

/// Every row sits in an explicit 48dp Sized Box; check the widget and its
/// rendered height so a taller row cannot pass by accident.
void _expectRowHeight(WidgetTester tester, Finder card) {
  final rows = find.descendant(of: card, matching: find.byType(Row)).evaluate().length;
  final boxes = find.descendant(
    of: card,
    matching: find.byWidgetPredicate((w) => w is SizedBox && w.height == 48),
  );
  expect(boxes, findsNWidgets(rows), reason: 'every menu row is 48dp tall');
  for (final element in boxes.evaluate()) {
    final box = tester.renderObject<RenderBox>(
      find.byElementPredicate((candidate) => candidate == element),
    );
    expect(box.size.height, closeTo(48, 0.5));
  }
}

/// Exactly the chosen row is tinted and ticked; a menu of actions has neither.
void _expectChosen(WidgetTester tester, Finder card, {required bool choice}) {
  final rows = tester
      .widgetList<PopupMenuRow>(
        find.descendant(of: card, matching: find.byType(PopupMenuRow)),
      )
      .toList();
  expect(rows.where((r) => r.selected).length, choice ? 1 : 0);
  expect(
    find.descendant(of: card, matching: find.byIcon(drawnIcon(Icons.check))),
    choice ? findsOneWidget : findsNothing,
  );
  for (final element in find
      .descendant(of: card, matching: find.byType(PopupMenuRow))
      .evaluate()) {
    final row = element.widget as PopupMenuRow;
    final fill = tester.widget<Material>(
      find
          .descendant(
            of: find.byElementPredicate((e) => e == element),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(
      fill.color,
      row.selected ? AppColors.of(element).accentTint : Colors.transparent,
    );
  }
}

void _surface(WidgetTester tester) {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Asserts the geometry rules for one card finder. [outerPad] is the card's
/// own horizontal padding around the row column (0 for AppPopupPanel, 8 for
/// HistoryMenuCard's Padding(all: menuPadding)). [iconSlot] is true when the
/// menu reserves the 20dp icon slot on every row; menus with no icons at all
/// start their labels at the padding instead.
void _expectContentSized(
  WidgetTester tester,
  Finder card, {
  required double outerPad,
  required bool iconSlot,
  bool choice = true,
}) {
  final box = tester.renderObject<RenderBox>(card);
  final lefts = <double>[];
  final labelLefts = <double>[];
  var widestText = 0.0;
  for (final element
      in find.descendant(of: card, matching: find.byType(Text)).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    widestText = math.max(
      widestText,
      paragraph.getMaxIntrinsicWidth(double.infinity),
    );
  }

  final rowFinder = find.descendant(of: card, matching: find.byType(Row));
  for (final element in rowFinder.evaluate()) {
    final row = element.widget as Row;
    expect(row.mainAxisSize, MainAxisSize.max, reason: 'row must fill card');
    expect(row.mainAxisAlignment, MainAxisAlignment.start,
        reason: 'no centred rows');

    final rowBox = tester.renderObject<RenderBox>(
      find.byElementPredicate((candidate) => candidate == element),
    );
    final children = <RenderBox>[];
    rowBox.visitChildren((child) {
      if (child is RenderBox) children.add(child);
    });
    expect(children.length, greaterThanOrEqualTo(iconSlot ? 2 : 1));
    lefts.add(children.first.localToGlobal(Offset.zero).dx);
    labelLefts.add(
      children[iconSlot ? 2 : 0].localToGlobal(Offset.zero).dx,
    );
  }
  expect(rowFinder, findsWidgets);
  _expectRowHeight(tester, card);
  _expectChosen(tester, card, choice: choice);

  // One common left edge for icons (or the label itself when there are no
  // icons) and one for labels.
  expect(lefts.every((x) => (x - lefts.first).abs() < 0.5), isTrue,
      reason: 'rows must share a left edge: $lefts');
  expect(labelLefts.every((x) => (x - labelLefts.first).abs() < 0.5), isTrue,
      reason: 'labels must share a left edge: $labelLefts');
  expect(labelLefts.first - lefts.first,
      closeTo(iconSlot ? _icon + _gap : 0, 0.5));

  final column = tester.widget<Column>(
    find.descendant(of: card, matching: find.byType(Column)).first,
  );
  expect(column.crossAxisAlignment, CrossAxisAlignment.stretch,
      reason: 'rows must stretch to the common width');

  // 1dp card border on each side.
  final natural = 2 * outerPad +
      2 * _rowPad +
      (iconSlot ? _icon + _gap : 0) +
      widestText +
      (choice ? _gap + _tick : 0) +
      2;
  final expected = math.min(math.max(natural, AppPopupPanel.minWidth),
      _screen.width - 2 * _edge);
  expect(box.size.width, closeTo(expected, 1.0),
      reason: 'card width must equal the widest row, clamped');
  expect(box.size.width, greaterThanOrEqualTo(AppPopupPanel.minWidth));
  expect(box.size.width, lessThanOrEqualTo(_screen.width - 2 * _edge));
}

void main() {
  final popupCases = <(String, List<PopupItem>)>[
    (
      '3-dots menu',
      [
        PopupItem(icon: Icons.dashboard_customize_outlined, label: 'Edit home', onTap: () {}),
        PopupItem(icon: Icons.sync, label: 'Sync now', onTap: () {}),
        PopupItem(icon: Icons.sms_outlined, label: 'Check payments', onTap: () {}),
        PopupItem(icon: Icons.computer_outlined, label: 'Link to PC', onTap: () {}),
        PopupItem(icon: Icons.tune, label: 'Settings', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'account picker',
      [
        PopupItem(icon: Icons.layers_outlined, label: 'All Accounts', selected: true, onTap: () {}),
        PopupItem(icon: Icons.person_outline, label: 'Personal', onTap: () {}),
        PopupItem(icon: Icons.work_outline, label: 'Business', onTap: () {}),
        PopupItem(icon: Icons.add, label: 'Add account', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'short labels clamp to the minimum',
      [
        PopupItem(icon: Icons.circle, label: 'A', onTap: () {}),
        PopupItem(icon: Icons.circle, label: 'B', onTap: () {}),
      ],
    ),
    (
      'long label clamps to the screen',
      [
        PopupItem(icon: Icons.circle, label: 'A very long label that cannot fit inside the screen gutter at all', onTap: () {}),
        PopupItem(icon: Icons.circle, label: 'Short', onTap: () {}),
      ],
    ),
  ];

  for (final (name, items) in popupCases) {
    testWidgets('AppPopupPanel - $name', (tester) async {
      _surface(tester);
      await _pump(tester, AppPopupPanel(items: items));
      _expectContentSized(tester, find.byType(AppPopupPanel), outerPad: 8,
          iconSlot: true, choice: items.any((i) => i.selected));
      expect(tester.takeException(), isNull);
    });
  }

  final historyCases = <(String, List<HistoryMenuItem>, String, bool)>[
    (
      'period - This month / Last month / Current FY / All time / Custom Range',
      const [
        HistoryMenuItem(value: 'month', label: 'This month'),
        HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
        HistoryMenuItem(value: 'fy', label: 'Current FY'),
        HistoryMenuItem(value: 'all', label: 'All time'),
        HistoryMenuItem(
          value: 'custom',
          label: 'Custom Range',
          icon: Icons.calendar_month_outlined,
          dividerBefore: true,
        ),
      ],
      'fy',
      true,
    ),
    (
      'period without Custom Range has no icons',
      const [
        HistoryMenuItem(value: 'month', label: 'This month'),
        HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
        HistoryMenuItem(value: 'fy', label: 'Current FY'),
        HistoryMenuItem(value: 'all', label: 'All time'),
      ],
      'all',
      false,
    ),
    (
      'type - All / Expense / Income',
      const [
        HistoryMenuItem(value: 'all', label: 'All'),
        HistoryMenuItem(value: 'expense', label: 'Expense'),
        HistoryMenuItem(value: 'income', label: 'Income'),
      ],
      'expense',
      false,
    ),
    (
      'Category',
      [
        const HistoryMenuItem(value: 'all', label: 'All categories'),
        HistoryMenuItem(value: 'food', label: 'Food', icon: Icons.restaurant),
        HistoryMenuItem(value: 'travel', label: 'Travel', icon: Icons.flight),
        HistoryMenuItem(value: 'home', label: 'Home', icon: Icons.home),
      ],
      'travel',
      true,
    ),
    (
      'Payment',
      [
        const HistoryMenuItem(value: 'all', label: 'All methods'),
        HistoryMenuItem(value: 'cash', label: 'Cash', icon: Icons.money),
        HistoryMenuItem(value: 'bank', label: 'Bank', icon: Icons.account_balance),
        HistoryMenuItem(value: 'card', label: 'Card', icon: Icons.credit_card),
        HistoryMenuItem(value: 'ewallet', label: 'E-wallet', icon: Icons.account_balance_wallet),
      ],
      'card',
      true,
    ),
    (
      'Event',
      [
        const HistoryMenuItem(value: 'all', label: 'All events'),
        HistoryMenuItem(value: 'trek', label: 'Trek', icon: Icons.hiking),
        HistoryMenuItem(value: 'wedding', label: 'Wedding', icon: Icons.celebration),
      ],
      'trek',
      true,
    ),
    (
      'account filter',
      [
        const HistoryMenuItem(value: 'all', label: 'All Accounts'),
        HistoryMenuItem(value: 'personal', label: 'Personal', icon: Icons.person_outline),
        HistoryMenuItem(value: 'business', label: 'Business', icon: Icons.work_outline),
      ],
      'personal',
      true,
    ),
    (
      'sort - Newest / Oldest / Highest / Lowest',
      const [
        HistoryMenuItem(value: 'newest', label: 'Newest first'),
        HistoryMenuItem(value: 'oldest', label: 'Oldest first'),
        HistoryMenuItem(value: 'high', label: 'Highest amount'),
        HistoryMenuItem(value: 'low', label: 'Lowest amount'),
      ],
      'newest',
      false,
    ),
  ];

  for (final (name, items, selected, iconSlot) in historyCases) {
    testWidgets('HistoryMenuCard - $name', (tester) async {
      _surface(tester);
      await _pump(tester, HistoryMenuCard(
        items: items,
        selected: selected,
        onSelected: (_) {},
      ));
      _expectContentSized(tester, find.byType(HistoryMenuCard), outerPad: 8,
          iconSlot: iconSlot);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('anchored menus sit 20dp from the right and 8dp below the button', (tester) async {
    _surface(tester);
    await _pump(tester, Column(
      children: [
        const SizedBox(height: 100),
        AppPopupMenu(
          buttonKey: const Key('menu-button'),
          items: [
            PopupItem(icon: Icons.sync, label: 'Sync now', onTap: () {}),
            PopupItem(icon: Icons.tune, label: 'Settings', onTap: () {}),
          ],
        ),
      ],
    ));
    await tester.tap(find.byKey(const Key('menu-button')));
    await tester.pumpAndSettle();

    final panel = tester.renderObject<RenderBox>(find.byType(AppPopupPanel));
    final topLeft = panel.localToGlobal(Offset.zero);
    expect(topLeft.dy, closeTo(100 + 48 + 8, 1.0));
    final right = panel.localToGlobal(Offset(panel.size.width, 0)).dx;
    expect(right, closeTo(_screen.width - _edge, 1.0));
    _expectContentSized(tester, find.byType(AppPopupPanel), outerPad: 8,
        iconSlot: true, choice: false);
    expect(tester.takeException(), isNull);
  });

  // Menus open in an overlay above the page, where plain text used to get
  // Flutter's yellow double underline ("Expense" in the Category menu).
  testWidgets('a section header in an open menu is plain text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: const Scaffold(body: SizedBox.expand()),
      ),
    );
    final entry = OverlayEntry(
      builder: (_) => Align(
        child: HistoryMenuCard(
          items: const [
            HistoryMenuItem(value: 'all', label: 'All categories'),
            HistoryMenuItem.header('Expense'),
            HistoryMenuItem(value: 'food', label: 'Food'),
          ],
          selected: 'all',
          onSelected: (_) {},
        ),
      ),
    );
    addTearDown(entry.dispose);
    tester.state<NavigatorState>(find.byType(Navigator)).overlay!.insert(entry);
    await tester.pumpAndSettle();
    for (final label in const ['Expense', 'All categories', 'Food']) {
      final line = tester.widget<RichText>(
        find.descendant(
          of: find.text(label),
          matching: find.byType(RichText),
        ),
      );
      expect(
        line.text.style!.decoration ?? TextDecoration.none,
        TextDecoration.none,
        reason: label,
      );
    }
    entry.remove();
  });
}
