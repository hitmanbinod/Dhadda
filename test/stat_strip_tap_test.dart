// A money bar cell with onTap is a button; one without behaves as before.
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const red = Color(0xFFC62828);

  Future<void> show(WidgetTester tester, StatStrip strip) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: Scaffold(
          body: Align(alignment: Alignment.topCenter, child: strip),
        ),
      ),
    );
  }

  testWidgets('the whole cell taps, and a long amount does not replay', (
    tester,
  ) async {
    var taps = 0;
    await show(
      tester,
      StatStrip(
        items: [
          StatItem('Spent', 123456789012, red, onTap: () => taps++),
          const StatItem('Income', 5, red),
          const StatItem('Lent out', 5, red),
        ],
      ),
    );
    // The first glide runs to its end.
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stat-glide')), findsOneWidget);
    await tester.tap(find.byKey(const Key('stat-glide')));
    await tester.pumpAndSettle();
    expect(taps, 1);
    // The edge of the cell taps too, inside the card's round corner.
    final label = tester.getTopLeft(find.text('Spent'));
    await tester.tapAt(Offset(12, label.dy));
    await tester.pumpAndSettle();
    expect(taps, 2);
    await tester.tap(find.byKey(const Key('stat-glide')));
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('without onTap a tap still replays, and nothing is a button', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      const StatStrip(
        items: [
          StatItem('Spent', 123456789012, red),
          StatItem('Income', 5, red),
          StatItem('Lent out', 5, red),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InkWell), findsNothing);
    await tester.tap(find.byKey(const Key('stat-glide')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    handle.dispose();
  });
}
