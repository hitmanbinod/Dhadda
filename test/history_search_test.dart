// Regression: the History search field's trailing sort/clear icons must keep
// a full tap target and stay inside the field at narrow widths.
import 'package:expense/theme/app_icons.dart';
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = ExpenseStore(domainOverride: PrefsDomainStore(prefs));
  await store.load();
  await tester.pumpWidget(ChangeNotifierProvider<ExpenseStore>.value(
    value: store,
    child: MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: const Scaffold(body: HistoryScreen()),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [360.0, 424.0]) {
    testWidgets('search icons stay inside the field at ${width.round()}dp', (
      tester,
    ) async {
      await _pump(tester, width);
      final field = tester.getRect(find.byKey(const Key('history-search')));

      void expectInside(Rect icon) {
        expect(icon.left, greaterThanOrEqualTo(field.left));
        expect(icon.right, lessThanOrEqualTo(field.right));
        expect(icon.top, greaterThanOrEqualTo(field.top));
        expect(icon.bottom, lessThanOrEqualTo(field.bottom));
      }

      expectInside(tester.getRect(find.byWidgetPredicate(
        (w) => w is Icon && w.icon == drawnIcon(Icons.swap_vert),
      )));

      // The magnifier stands 16dp inside the round field, the pill's calendar
      // 13dp inside its own edge.
      final magnifier = tester.getRect(find.byWidgetPredicate(
        (w) => w is Icon && w.icon == drawnIcon(Icons.search),
      ));
      final calendar = tester.getRect(find.byWidgetPredicate(
        (w) => w is Icon && w.icon == drawnIcon(Icons.calendar_month_outlined),
      ));
      expect(magnifier.center.dx, closeTo(calendar.center.dx + 4, 1.5));

      await tester.enterText(
        find.byKey(const Key('history-search')),
        'momo',
      );
      await tester.pumpAndSettle();
      expectInside(tester.getRect(find.byWidgetPredicate(
        (w) => w is Icon && w.icon == drawnIcon(Icons.swap_vert),
      )));
      expectInside(tester.getRect(find.byWidgetPredicate(
        (w) => w is Icon && w.icon == drawnIcon(Icons.close),
      )));

      for (final button in find.byType(IconButton).evaluate()) {
        final widget = button.widget as IconButton;
        if ((widget.tooltip ?? '').startsWith('Sort:') ||
            widget.tooltip == 'Clear search') {
          final constraints = widget.constraints ?? const BoxConstraints();
          expect(constraints.minWidth, Sizes.minTap);
          expect(constraints.minHeight, Sizes.minTap);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
