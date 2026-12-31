// Added for the menu audit: every fixed menu/chip/tab is checked for the
// shared geometry, one tinted, ticked choice and fully opaque labels in
// BOTH light and dark themes. Existing tests are left in place.
import 'dart:math' as math;

import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:expense/widgets/menu_icons.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/settings_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _screen = Size(360, 740);
const _edge = 20.0;
const _rowPad = 12.0;
const _icon = 22.0;
const _gap = 12.0;
const _tick = 20.0;

void _surface(WidgetTester tester) {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child,
  Brightness brightness,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), brightness),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

/// All label Text objects use a fully opaque colour (no faded theme role or
/// alpha animation), in light and dark.
void _expectOpaqueLabels(WidgetTester tester, Finder card) {
  final labels = find.descendant(of: card, matching: find.byType(Text));
  expect(labels, findsWidgets);
  for (final element in labels.evaluate()) {
    final text = element.widget as Text;
    final color = text.style?.color;
    if (color != null) {
      expect(color.alpha, 255, reason: 'faded label: ${text.data}');
    }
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

void _expectMenuCard(
  WidgetTester tester,
  Finder card, {
  required double outerPad,
  required bool iconSlot,
  bool choice = true,
}) {
  final box = tester.renderObject<RenderBox>(card);
  _expectOpaqueLabels(tester, card);

  final rows = find.descendant(of: card, matching: find.byType(Row));
  expect(rows, findsWidgets);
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

  final boxes = find.descendant(
    of: card,
    matching: find.byWidgetPredicate(
      (w) => w is SizedBox && w.height == 48,
    ),
  );
  expect(boxes, findsNWidgets(rows.evaluate().length),
      reason: 'every menu row is 48dp tall');
  for (final element in boxes.evaluate()) {
    final rowBox = tester.renderObject<RenderBox>(
      find.byElementPredicate((candidate) => candidate == element),
    );
    expect(rowBox.size.height, closeTo(48, 0.5));
  }

  for (final element in rows.evaluate()) {
    final row = element.widget as Row;
    expect(row.mainAxisSize, MainAxisSize.max);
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
  expect(lefts.every((x) => (x - lefts.first).abs() < 0.5), isTrue,
      reason: 'rows must share a left edge: $lefts');
  expect(labelLefts.every((x) => (x - labelLefts.first).abs() < 0.5), isTrue,
      reason: 'labels must share a left edge: $labelLefts');
  expect(labelLefts.first - lefts.first,
      closeTo(iconSlot ? _icon + _gap : 0, 0.5));

  final natural = 2 * outerPad +
      2 * _rowPad +
      (iconSlot ? _icon + _gap : 0) +
      widestText +
      (choice ? _gap + _tick : 0) +
      2;
  final expected = math.min(math.max(natural, 160.0), _screen.width - 2 * _edge);
  expect(box.size.width, closeTo(expected, 1.0),
      reason: 'width must hug the widest row, clamped to 160..screen-32');
  expect(box.size.width, greaterThanOrEqualTo(160.0));
  expect(box.size.width, lessThanOrEqualTo(_screen.width - 2 * _edge));

  _expectChosen(tester, card, choice: choice);
  expect(tester.takeException(), isNull);
}

void main() {
  final popupCases = <(String, List<PopupItem>)>[
    (
      'Home 3-dots reference',
      [
        PopupItem(icon: Icons.dashboard_customize_outlined, label: 'Edit home', onTap: () {}),
        PopupItem(icon: Icons.sync, label: 'Sync now', onTap: () {}),
        PopupItem(icon: Icons.tune, label: 'Settings', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'Account picker',
      [
        PopupItem(icon: menuBankAllIcon, label: 'All Accounts', selected: true, onTap: () {}),
        PopupItem(icon: Icons.person_outline, label: 'Personal', onTap: () {}),
        PopupItem(icon: Icons.add, label: 'Add account', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'Insights share',
      [
        PopupItem(icon: Icons.image_outlined, label: 'Share as image', onTap: () {}),
        PopupItem(icon: Icons.picture_as_pdf_outlined, label: 'Save as PDF', onTap: () {}),
        PopupItem(icon: Icons.checklist_outlined, label: 'Choose sections', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'Camera / Gallery chooser',
      [
        PopupItem(icon: Icons.photo_camera_outlined, label: 'Camera', onTap: () {}),
        PopupItem(icon: Icons.image_outlined, label: 'Gallery', onTap: () {}),
      ],
    ),
    (
      'Photo source menu',
      [
        PopupItem(icon: Icons.photo_camera_outlined, label: 'Take photo', onTap: () {}),
        PopupItem(icon: Icons.photo_library_outlined, label: 'Gallery', onTap: () {}),
        PopupItem(icon: Icons.delete_outline_rounded, label: 'Remove photo', dividerBefore: true, onTap: () {}),
      ],
    ),
  ];

  final historyCases = <(String, List<HistoryMenuItem>, String, bool)>[
    (
      'Period - no icons, Custom Range icon removed',
      const [
        HistoryMenuItem(value: 'month', label: 'This month'),
        HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
        HistoryMenuItem(value: 'fy', label: 'Current FY'),
        HistoryMenuItem(value: 'all', label: 'All time'),
        HistoryMenuItem(value: 'custom', label: 'Custom Range', dividerBefore: true),
      ],
      'fy',
      false,
    ),
    (
      'Type - receipt / trending-down / trending-up',
      const [
        HistoryMenuItem(value: 'all', label: 'All', icon: menuReceiptIcon),
        HistoryMenuItem(value: 'expense', label: 'Expense', icon: menuExpenseIcon),
        HistoryMenuItem(value: 'income', label: 'Income', icon: menuIncomeIcon),
      ],
      'expense',
      true,
    ),
    (
      'Category - All categories has grid icon',
      const [
        HistoryMenuItem(value: 'all', label: 'All categories', icon: menuAllIcon),
        HistoryMenuItem(value: 'food', label: 'Food', icon: Icons.restaurant),
      ],
      'food',
      true,
    ),
    (
      'Payment - All methods grid + E-wallet wallet icon',
      const [
        HistoryMenuItem(value: 'all', label: 'All methods', icon: menuAllIcon),
        HistoryMenuItem(value: 'cash', label: 'Cash', icon: Icons.money_outlined),
        HistoryMenuItem(value: 'bank', label: 'Bank', icon: Icons.account_balance_outlined),
        HistoryMenuItem(value: 'card', label: 'Card', icon: Icons.credit_card_outlined),
        HistoryMenuItem(value: 'ewallet', label: 'E-wallet', icon: Icons.account_balance_wallet_outlined),
      ],
      'ewallet',
      true,
    ),
    (
      'Event - All events has an icon',
      const [
        HistoryMenuItem(value: 'all', label: 'All events', icon: menuAllIcon),
        HistoryMenuItem(value: 'trek', label: 'Trek', icon: Icons.hiking),
      ],
      'trek',
      true,
    ),
    (
      'Account - All Accounts has bank icon',
      const [
        HistoryMenuItem(value: 'all', label: 'All Accounts', icon: menuBankAllIcon),
        HistoryMenuItem(value: 'personal', label: 'Personal', icon: Icons.person_outline),
      ],
      'personal',
      true,
    ),
    (
      'Sort - icon-free',
      const [
        HistoryMenuItem(value: 'newest', label: 'Newest first'),
        HistoryMenuItem(value: 'oldest', label: 'Oldest first'),
        HistoryMenuItem(value: 'high', label: 'Highest amount'),
        HistoryMenuItem(value: 'low', label: 'Lowest amount'),
      ],
      'newest',
      false,
    ),
    (
      'Compare - icon-free',
      const [
        HistoryMenuItem(value: 'off', label: 'Off'),
        HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
      ],
      'lastMonth',
      false,
    ),
    (
      'Currency picker - icon-free',
      const [
        HistoryMenuItem(value: 'NPR', label: 'NPR - Nepalese Rupee'),
        HistoryMenuItem(value: 'INR', label: 'INR - Indian Rupee'),
      ],
      'NPR',
      false,
    ),
    (
      'Rule Applies-to - icon trio',
      [
        HistoryMenuItem(value: 'any', label: 'Any', icon: menuTypeIcon('any')),
        HistoryMenuItem(value: 'expense', label: 'Expense', icon: menuExpenseIcon),
        HistoryMenuItem(value: 'income', label: 'Income', icon: menuIncomeIcon),
      ],
      'any',
      true,
    ),
    (
      'Event picker dialog - all rows have icons',
      const [
        HistoryMenuItem(value: '', label: 'No event', icon: menuAllIcon),
        HistoryMenuItem(value: 'new', label: 'Add new event', icon: Icons.add),
      ],
      'new',
      true,
    ),
    (
      'Person suggestions - icon-free',
      const [
        HistoryMenuItem(value: 'a', label: 'Anisha'),
        HistoryMenuItem(value: 'b', label: 'Bikash'),
      ],
      'a',
      false,
    ),
  ];

  for (final brightness in Brightness.values) {
    final theme = brightness == Brightness.dark ? 'dark' : 'light';
    for (final (name, items) in popupCases) {
      testWidgets('AppPopupPanel - $name ($theme)', (tester) async {
        _surface(tester);
        await _pump(tester, AppPopupPanel(items: items), brightness);
        _expectMenuCard(tester, find.byType(AppPopupPanel),
            outerPad: 8,
            iconSlot: true,
            choice: items.any((i) => i.selected));
        // The open animation is fade only: no text/card scaling transform.
        expect(
          find.descendant(
            of: find.byType(AppPopupPanel),
            matching: find.byType(Transform),
          ),
          findsNothing,
        );
      });
    }
    for (final (name, items, selected, iconSlot) in historyCases) {
      testWidgets('HistoryMenuCard - $name ($theme)', (tester) async {
        _surface(tester);
        await _pump(
          tester,
          HistoryMenuCard(items: items, selected: selected, onSelected: (_) {}),
          brightness,
        );
        _expectMenuCard(tester, find.byType(HistoryMenuCard),
            outerPad: 8, iconSlot: iconSlot);
      });
    }

    testWidgets('chips/tabs: accent label, flat tint, opaque text ($theme)',
        (tester) async {
      _surface(tester);
      await _pump(
        tester,
        Column(
          children: [
            AppFilterChip(label: 'Pending', active: true),
            AppFilterChip(label: 'Settled'),
            SegmentedTabs(
              labels: const ['Lent', 'Borrowed'],
              selectedIndex: 1,
              onChanged: (_) {},
            ),
            PillSegments(
              labels: const ['Light', 'Auto', 'Dark'],
              selected: 2,
              onChanged: (_) {},
            ),
          ],
        ),
        brightness,
      );
      _expectOpaqueLabels(tester, find.byType(AppFilterChip).first);
      _expectOpaqueLabels(tester, find.byType(SegmentedTabs));
      _expectOpaqueLabels(tester, find.byType(PillSegments));

      // The selected chip is one label over a flat accent tint. No hidden
      // second Text (bold-width reserve), no blur/shadow behind the glyphs.
      expect(
        find.descendant(
          of: find.byType(AppFilterChip).first,
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );
      final selectedChip = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(AppFilterChip).first,
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final chipDecoration = selectedChip.decoration as CardDecoration;
      // The active fill is a solid alpha-blend, not an alpha-reduced paint.
      expect((chipDecoration.fill.a * 255).round(), 255);
      expect(
        tester.widget<Text>(find.text('Pending')).style?.fontWeight,
        FontWeight.w500,
      );
      expect(
        tester.widget<Text>(find.text('Settled')).style?.fontWeight,
        FontWeight.w500,
      );
      expect(
        tester.widget<Text>(find.text('Settled')).style?.shadows ??
            const <Shadow>[],
        isEmpty,
      );
      // No animated selected pill/background behind any segment.
      expect(
        find.descendant(
          of: find.byType(SegmentedTabs),
          matching: find.byType(AnimatedContainer),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(PillSegments),
          matching: find.byType(AnimatedContainer),
        ),
        findsNothing,
      );
      // Every label has the same stable weight: no bold-width selection jump.
      for (final element
          in find.descendant(of: find.byType(SegmentedTabs), matching: find.byType(Text)).evaluate()) {
        expect((element.widget as Text).style?.fontWeight, FontWeight.w600);
      }
      for (final element in find
          .descendant(of: find.byType(PillSegments), matching: find.byType(Text))
          .evaluate()) {
        expect((element.widget as Text).style?.fontWeight, FontWeight.w600);
      }
    });
  }
}
