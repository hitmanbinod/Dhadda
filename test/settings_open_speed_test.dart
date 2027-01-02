import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/settings_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pay_apps_support.dart';

/// Opening Settings: what is built while the page slides in, and what is asked
/// of Android for it.
void main() {
  testWidgets('the page slides in without being built again', (tester) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final phone = twoApps();
    final store = ExpenseStore();
    await store.load();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          navigatorKey: nav,
          theme: AppTheme.build(const Color(0xFF28638A), Brightness.light),
          home: const Scaffold(),
        ),
      ),
    );
    phone.calls.clear();

    var rows = 0;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (element.widget is SettingsRow) rows++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => SettingsScreen(engine: engine)),
    );
    final clock = Stopwatch()..start();
    await tester.pump();
    final first = clock.elapsedMicroseconds;
    final firstRows = rows;
    rows = 0;
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final moving = rows;
    await tester.pumpAndSettle();
    rows = 0;
    store.notifyListeners();
    await tester.pump();
    debugOnRebuildDirtyWidget = null;
    debugPrint(
      'first frame $first us, $firstRows rows; moving $moving rows; '
      'store change $rows rows; android ${phone.calls}',
    );
    // Neither built again nor, further down, built for the first time.
    expect(moving, 0);
    expect(rows, 0);
    // Not the apps with their icons.
    expect(phone.calls, ['status']);
  });
}
