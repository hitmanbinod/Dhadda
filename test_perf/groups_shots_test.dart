// Visual check of the Groups screens with sample data (not part of the
// suite). Writes PNGs next to this file:
//   flutter test test_perf/groups_shots_test.dart --update-goldens
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';

import 'package:expense/groups.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    final icons = File('${dir.path}/materialicons-regular.otf');
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(
      Future.value(ByteData.view((await icons.readAsBytes()).buffer)),
    );
    await iconLoader.load();
  });

  Future<(ExpenseStore, String)> sample() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final id = await store.addGroup('Pokhara trip', memberNames: ['Ana', 'Bikash']);
    final m = store.groups.single.members;
    await store.addGroupExpense(
      groupId: id,
      title: 'Hotel',
      total: 6000,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: [for (final x in m) GroupShare(id: '', memberId: x.id, amount: 2000)],
    );
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 1500,
      paidByMemberId: m[1].id,
      splitMethod: kSplitEqual,
      shares: [for (final x in m) GroupShare(id: '', memberId: x.id, amount: 500)],
    );
    await store.addGroupSettlement(
      groupId: id,
      fromMemberId: m[2].id,
      toMemberId: kYouMemberId,
      amount: 1000,
    );
    return (store, id);
  }

  Future<void> shot(
    WidgetTester tester,
    ExpenseStore store,
    Widget child,
    String name, {
    Future<void> Function()? then,
    Brightness b = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.build(const Color(0xFFB4602F), b),
            home: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (then != null) await then();
    await expectLater(find.byKey(const Key('shot')), matchesGoldenFile('shots/$name.png'));
  }

  testWidgets('detail', (tester) async {
    final (store, id) = await sample();
    await shot(tester, store, GroupDetailScreen(store: store, groupId: id), 'detail');
  });

  testWidgets('add equal', (tester) async {
    final (store, id) = await sample();
    await shot(tester, store, SplitBillScreen(store: store, groupId: id), 'add_equal',
        then: () async {
      await tester.enterText(find.byKey(const Key('split-title')), 'Taxi');
      await tester.enterText(find.byKey(const Key('amount-input')), '900');
      await tester.pumpAndSettle();
    });
  });

  testWidgets('add exact', (tester) async {
    final (store, id) = await sample();
    await shot(tester, store, SplitBillScreen(store: store, groupId: id), 'add_exact',
        then: () async {
      await tester.enterText(find.byKey(const Key('amount-input')), '900');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('split-method')));
      await tester.pumpAndSettle();
      tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(1);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('split-share-$kYouMemberId')), '400');
      await tester.pumpAndSettle();
    });
  });

  testWidgets('settle', (tester) async {
    final (store, id) = await sample();
    await shot(tester, store, GroupDetailScreen(store: store, groupId: id), 'settle',
        then: () async {
      await tester.tap(find.byKey(const Key('settle-pay-0')));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('groups tab', (tester) async {
    final (store, _) = await sample();
    await shot(tester, store, const Scaffold(body: LentScreen()), 'groups_tab',
        b: Brightness.dark, then: () async {
      await tester.tap(find.text('Groups'));
      await tester.pumpAndSettle();
    });
  });
}
