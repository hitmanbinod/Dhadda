// Section 1: popup/menu cards hug their widest row while every row keeps a
// common left edge for its icon and its label. No row is horizontally centred.
import 'dart:math' as math;

import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _screen = Size(360, 740);
const _edge = 16.0;
const _icon = 20.0;
const _gap = 12.0;
const _rowPad = 16.0;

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

/// A selected row is an accent label, never a filled pill. Inspect the
/// wrapper chain between each row and the column, where a highlight would
/// be drawn; badges inside a row (tags) are not selection backgrounds.
void _expectNoSelectedBackground(WidgetTester tester, Finder card) {
  final column = find
      .descendant(of: card, matching: find.byType(Column))
      .first
      .evaluate()
      .single;
  for (final row in find.descendant(of: card, matching: find.byType(Row)).evaluate()) {
    row.visitAncestorElements((ancestor) {
      if (ancestor == column) return false;
      final widget = ancestor.widget;
      Color? color;
      if (widget is DecoratedBox && widget.decoration is BoxDecoration) {
        color = (widget.decoration as BoxDecoration).color;
      } else if (widget is Container && widget.decoration is BoxDecoration) {
        color = (widget.decoration! as BoxDecoration).color;
      }
      expect(color, isNull, reason: 'no selected-row pill/background');
      return true;
    });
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

/// Asserts the three geometry rules for one card finder. [outerPad] is the
/// card's own horizontal padding around the row column (0 for AppPopupPanel,
/// 8 for HistoryMenuCard's Padding(all: menuPadding)).
void _expectContentSized(
  WidgetTester tester,
  Finder card, {
  required double outerPad,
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
    expect(children.length, greaterThanOrEqualTo(2));
    lefts.add(children.first.localToGlobal(Offset.zero).dx);
    labelLefts.add(children.last.localToGlobal(Offset.zero).dx);
  }
  expect(rowFinder, findsWidgets);
  _expectRowHeight(tester, card);
  _expectNoSelectedBackground(tester, card);

  // One common left edge for icons and one for labels.
  expect(lefts.every((x) => (x - lefts.first).abs() < 0.5), isTrue,
      reason: 'icons must share a left edge: $lefts');
  expect(labelLefts.every((x) => (x - labelLefts.first).abs() < 0.5), isTrue,
      reason: 'labels must share a left edge: $labelLefts');
  expect(labelLefts.first - lefts.first, closeTo(_icon + _gap, 0.5));

  final column = tester.widget<Column>(
    find.descendant(of: card, matching: find.byType(Column)).first,
  );
  expect(column.crossAxisAlignment, CrossAxisAlignment.stretch,
      reason: 'rows must stretch to the common width');

  // 1dp card border on each side.
  final natural =
      2 * outerPad + 2 * _rowPad + _icon + _gap + widestText + 2;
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
        PopupItem(icon: Icons.document_scanner_outlined, label: 'Scan messages', onTap: () {}),
        PopupItem(icon: Icons.computer_outlined, label: 'Link to PC', onTap: () {}),
        PopupItem(icon: Icons.tune, label: 'Settings', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'account picker',
      [
        PopupItem(icon: Icons.account_balance, label: 'All Accounts', selected: true, onTap: () {}),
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
      _expectContentSized(tester, find.byType(AppPopupPanel), outerPad: 0);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  final historyCases = <(String, List<HistoryMenuItem>, String)>[
    (
      'All / Expense / Income',
      const [
        HistoryMenuItem(value: 'all', label: 'All'),
        HistoryMenuItem(value: 'expense', label: 'Expense'),
        HistoryMenuItem(value: 'income', label: 'Income'),
      ],
      'all',
    ),
    (
      'Payment filter',
      [
        const HistoryMenuItem(value: 'all', label: 'All methods'),
        HistoryMenuItem(value: 'cash', label: 'Cash', icon: Icons.money),
        HistoryMenuItem(value: 'bank', label: 'Bank', icon: Icons.account_balance),
        HistoryMenuItem(value: 'card', label: 'Card', icon: Icons.credit_card),
        HistoryMenuItem(value: 'ewallet', label: 'E-wallet', icon: Icons.account_balance_wallet),
      ],
      'card',
    ),
    (
      'Category filter',
      const [
        HistoryMenuItem(value: 'all', label: 'All categories'),
      ],
      'all',
    ),
    (
      'Sort menu',
      const [
        HistoryMenuItem(value: 'newest', label: 'Newest first'),
        HistoryMenuItem(value: 'oldest', label: 'Oldest first'),
        HistoryMenuItem(value: 'high', label: 'Highest amount'),
      ],
      'newest',
    ),
  ];

  for (final (name, items, selected) in historyCases) {
    testWidgets('HistoryMenuCard - $name', (tester) async {
      _surface(tester);
      await _pump(tester, HistoryMenuCard(
        items: items,
        selected: selected,
        onSelected: (_) {},
      ));
      _expectContentSized(tester, find.byType(HistoryMenuCard), outerPad: 8);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('anchored menus sit 16dp from the right and 8dp below the button', (tester) async {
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
    _expectContentSized(tester, find.byType(AppPopupPanel), outerPad: 0);
    expect(tester.takeException(), isNull);
  });
}
