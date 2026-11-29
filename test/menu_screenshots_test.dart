// Captures every menu in docs/menu-audit.md in light AND dark theme to
// build/visual_checks/menus/. Structural pass/fail stays in
// menu_audit_geometry_test.dart; these PNGs are for visual review only.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:expense/widgets/menu_icons.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/settings_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (!dir.existsSync()) return;
    final loader = FontLoader('Roboto');
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.ttf') || f.path.contains('condensed')) continue;
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
    // Without this the menu glyphs render as empty squares in widget tests.
    final icons = File('${dir.path}/materialicons-regular.otf');
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons');
      final bytes = await icons.readAsBytes();
      iconLoader.addFont(Future.value(ByteData.view(bytes.buffer)));
      await iconLoader.load();
    }
  });

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    Widget child,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(
      () => boundary.toImage(pixelRatio: 2.0),
    );
    final data = await tester.runAsync(() async {
      if (image == null) return null;
      return image.toByteData(format: ui.ImageByteFormat.png);
    });
    expect(data, isNotNull);
    final out = File(
      'build/visual_checks/menus/${name}_${brightness.name}.png',
    );
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(data!.buffer.asUint8List());
  }

  final popups = <(String, List<PopupItem>)>[
    (
      'home_more',
      [
        PopupItem(icon: Icons.dashboard_customize_outlined, label: 'Edit home', onTap: () {}),
        PopupItem(icon: Icons.sync, label: 'Sync now', onTap: () {}),
        PopupItem(icon: Icons.tune, label: 'Settings', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'account_picker',
      [
        PopupItem(icon: menuBankAllIcon, label: 'All Accounts', selected: true, onTap: () {}),
        PopupItem(icon: Icons.person_outline, label: 'Personal', onTap: () {}),
        PopupItem(icon: Icons.add, label: 'Add account', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'insights_share',
      [
        PopupItem(icon: Icons.image_outlined, label: 'Share as image', onTap: () {}),
        PopupItem(icon: Icons.picture_as_pdf_outlined, label: 'Save as PDF', onTap: () {}),
        PopupItem(icon: Icons.checklist_outlined, label: 'Choose sections', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'camera_gallery',
      [
        PopupItem(icon: Icons.photo_camera_outlined, label: 'Camera', onTap: () {}),
        PopupItem(icon: Icons.image_outlined, label: 'Gallery', onTap: () {}),
      ],
    ),
    (
      'photo_source',
      [
        PopupItem(icon: Icons.photo_camera_outlined, label: 'Take photo', onTap: () {}),
        PopupItem(icon: Icons.photo_library_outlined, label: 'Gallery', onTap: () {}),
        PopupItem(icon: Icons.delete_outline_rounded, label: 'Remove photo', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'entry_more',
      [
        PopupItem(icon: Icons.share, label: 'Share', onTap: () {}),
        PopupItem(icon: Icons.call_split, label: 'Split expense', tag: 'Soon', onTap: () {}),
        PopupItem(icon: Icons.delete_outline, label: 'Delete expense', dividerBefore: true, onTap: () {}),
      ],
    ),
    (
      'receipt_options',
      [
        PopupItem(icon: Icons.add_a_photo_outlined, label: 'Add receipt', onTap: () {}),
        PopupItem(icon: Icons.swap_horiz, label: 'Replace receipt', onTap: () {}),
        PopupItem(icon: Icons.delete_outline, label: 'Delete receipt', dividerBefore: true, onTap: () {}),
      ],
    ),
  ];

  final history = <(String, List<HistoryMenuItem>, String)>[
    (
      'history_period',
      const [
        HistoryMenuItem(value: 'month', label: 'This month'),
        HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
        HistoryMenuItem(value: 'fy', label: 'Current FY'),
        HistoryMenuItem(value: 'all', label: 'All time'),
        HistoryMenuItem(value: 'custom', label: 'Custom Range', dividerBefore: true),
      ],
      'fy',
    ),
    (
      'history_type',
      const [
        HistoryMenuItem(value: 'all', label: 'All', icon: menuReceiptIcon),
        HistoryMenuItem(value: 'expense', label: 'Expense', icon: menuExpenseIcon),
        HistoryMenuItem(value: 'income', label: 'Income', icon: menuIncomeIcon),
      ],
      'expense',
    ),
    (
      'history_category',
      const [
        HistoryMenuItem(value: 'all', label: 'All categories', icon: menuAllIcon),
        HistoryMenuItem(value: 'food', label: 'Food', icon: Icons.restaurant),
        HistoryMenuItem(value: 'travel', label: 'Travel', icon: Icons.flight),
      ],
      'food',
    ),
    (
      'history_payment',
      const [
        HistoryMenuItem(value: 'all', label: 'All methods', icon: menuAllIcon),
        HistoryMenuItem(value: 'cash', label: 'Cash', icon: Icons.money_outlined),
        HistoryMenuItem(value: 'bank', label: 'Bank', icon: Icons.account_balance_outlined),
        HistoryMenuItem(value: 'card', label: 'Card', icon: Icons.credit_card_outlined),
        HistoryMenuItem(value: 'ewallet', label: 'E-wallet', icon: Icons.account_balance_wallet_outlined),
      ],
      'card',
    ),
    (
      'history_event',
      const [
        HistoryMenuItem(value: 'all', label: 'All events', icon: menuAllIcon),
        HistoryMenuItem(value: 'trek', label: 'Trek', icon: Icons.hiking),
      ],
      'trek',
    ),
    (
      'history_account',
      const [
        HistoryMenuItem(value: 'all', label: 'All Accounts', icon: menuBankAllIcon),
        HistoryMenuItem(value: 'personal', label: 'Personal', icon: Icons.person_outline),
        HistoryMenuItem(value: 'business', label: 'Business', icon: Icons.work_outline),
      ],
      'personal',
    ),
    (
      'history_sort',
      const [
        HistoryMenuItem(value: 'newest', label: 'Newest first'),
        HistoryMenuItem(value: 'oldest', label: 'Oldest first'),
        HistoryMenuItem(value: 'high', label: 'Highest amount'),
        HistoryMenuItem(value: 'low', label: 'Lowest amount'),
      ],
      'newest',
    ),
    (
      'insights_compare',
      const [
        HistoryMenuItem(value: 'off', label: 'Off'),
        HistoryMenuItem(value: 'previousMonth', label: 'Previous month'),
        HistoryMenuItem(value: 'previousYear', label: 'Previous year'),
      ],
      'previousMonth',
    ),
    (
      'currency_dialog',
      const [
        HistoryMenuItem(value: 'NPR', label: 'NPR - Nepalese Rupee'),
        HistoryMenuItem(value: 'INR', label: 'INR - Indian Rupee'),
        HistoryMenuItem(value: 'USD', label: 'USD - US Dollar'),
      ],
      'NPR',
    ),
    (
      'sms_candidates',
      const [
        HistoryMenuItem(value: '1', label: '+1200 Tea · eSewa · 20 Nov'),
        HistoryMenuItem(value: '2', label: '-650 Shop · Nabil · 19 Nov'),
      ],
      '1',
    ),
  ];

  for (final brightness in Brightness.values) {
    for (final (name, items) in popups) {
      testWidgets('capture $name ${brightness.name}', (tester) async {
        await capture(tester, name, brightness, AppPopupPanel(items: items));
      });
    }
    for (final (name, items, selected) in history) {
      testWidgets('capture $name ${brightness.name}', (tester) async {
        await capture(
          tester,
          name,
          brightness,
          HistoryMenuCard(
            items: items,
            selected: selected,
            onSelected: (_) {},
          ),
        );
      });
    }
    testWidgets('capture chips and tabs ${brightness.name}', (tester) async {
      await capture(
        tester,
        'chips_and_tabs',
        brightness,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                AppFilterChip(label: 'Pending', active: true),
                SizedBox(width: 8),
                AppFilterChip(label: 'Settled'),
                SizedBox(width: 8),
                AppFilterChip(label: 'All'),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: 280,
              child: SegmentedTabs(
                labels: const ['Lent', 'Borrowed'],
                selectedIndex: 1,
                onChanged: (_) {},
              ),
            ),
            const SizedBox(height: 12),
            PillSegments(
              labels: const ['Light', 'Auto', 'Dark'],
              selected: 1,
              onChanged: (_) {},
            ),
          ],
        ),
      );
    });
  }
}
