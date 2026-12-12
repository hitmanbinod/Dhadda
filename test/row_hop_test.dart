import 'dart:math' as math;

import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_list_row.dart';
import 'package:expense/widgets/category_tile.dart';
import 'package:expense/widgets/swipe_to_delete.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Icon hop on long press: nothing moves for 100ms, the tile eases to 0.88 by
/// 480ms, the press fires at 500ms and the page opens 150ms into the hop. A
/// tap opens at once; scroll, swipe or reduced motion never hop.
void main() {
  var taps = 0;
  var opens = 0;
  late ScrollController scroll;

  setUp(() {
    taps = 0;
    opens = 0;
    scroll = ScrollController();
  });
  tearDown(() => scroll.dispose());

  const cat = Category(id: 'food', name: 'Food', icon: 0xe532, color: 0xFFEF6C00);

  Future<void> pump(WidgetTester tester, {bool reduceMotion = false}) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(400, 800),
            disableAnimations: reduceMotion,
          ),
          child: Scaffold(
            body: ListView.builder(
              controller: scroll,
              itemCount: 30,
              itemBuilder: (context, i) => SwipeToDelete(
                key: ValueKey(i),
                onDelete: () {},
                child: AppListRow(
                  category: cat,
                  title: 'Row $i',
                  amount: '100',
                  onTap: () => taps++,
                  onLongPress: () => opens++,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder row0() => find.text('Row 0');

  double tileScale(WidgetTester tester) {
    final t = tester.widget<Transform>(
      find.byWidgetPredicate((w) => w is Transform && w.child is CategoryTile).first,
    );
    final m = t.transform;
    return math.sqrt(m.entry(0, 0) * m.entry(0, 0) + m.entry(1, 0) * m.entry(1, 0));
  }

  const ms = Duration(milliseconds: 1);

  /// Advances in 10ms frames, so timers and tickers start where they would.
  Future<void> advance(WidgetTester tester, int millis) async {
    for (var i = 0; i < millis ~/ 10; i++) {
      await tester.pump(ms * 10);
    }
  }

  testWidgets('hold 500ms hops and opens exactly one page after 150ms', (
    tester,
  ) async {
    await pump(tester);
    final g = await tester.startGesture(tester.getCenter(row0()));
    await advance(tester, 90);
    expect(tileScale(tester), 1.0, reason: 'first 100ms: nothing moves');
    await advance(tester, 200); // 290ms
    expect(tileScale(tester), lessThan(1.0));
    expect(tileScale(tester), greaterThan(0.88));
    await advance(tester, 190); // 480ms
    expect(tileScale(tester), closeTo(0.88, 0.01));
    await advance(tester, 30); // 510ms: the long press fired
    expect(opens, 0, reason: 'not yet: the hop plays first');
    await advance(tester, 60); // ~65ms into the hop: bigger than rest
    expect(tileScale(tester), greaterThan(0.95));
    await advance(tester, 100); // 165ms into the hop
    expect(opens, 1);
    await advance(tester, 200);
    await g.up();
    await tester.pumpAndSettle();
    expect(opens, 1, reason: 'one page only');
    expect(taps, 0);
    expect(tileScale(tester), 1.0);
  });

  testWidgets('release at 300ms is a tap: eases back, no hop, no long press', (
    tester,
  ) async {
    await pump(tester);
    final g = await tester.startGesture(tester.getCenter(row0()));
    await advance(tester, 300);
    expect(tileScale(tester), lessThan(1.0));
    await g.up();
    await tester.pump();
    expect(taps, 1, reason: 'a release is a tap, as it always was');
    await advance(tester, 250);
    await tester.pumpAndSettle();
    expect(opens, 0);
    expect(tileScale(tester), 1.0);
  });

  testWidgets('a vertical scroll during the hold cancels it', (tester) async {
    await pump(tester);
    final g = await tester.startGesture(tester.getCenter(row0()));
    await advance(tester, 250);
    expect(tileScale(tester), lessThan(1.0));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -8));
      await tester.pump(ms * 16);
    }
    await advance(tester, 300);
    expect(tileScale(tester), 1.0);
    await advance(tester, 700);
    await g.up();
    await tester.pumpAndSettle();
    expect(opens, 0);
    expect(taps, 0);
    expect(scroll.offset, greaterThan(20));
  });

  testWidgets('a sideways swipe during the hold cancels it', (tester) async {
    await pump(tester);
    final g = await tester.startGesture(tester.getCenter(row0()));
    await advance(tester, 250);
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(-6, 0));
      await tester.pump(ms * 16);
    }
    await advance(tester, 300);
    expect(tileScale(tester), 1.0);
    await advance(tester, 700);
    await g.up();
    await tester.pumpAndSettle();
    expect(opens, 0);
  });

  testWidgets('a tap opens at once with no hop', (tester) async {
    await pump(tester);
    await tester.tap(row0());
    expect(taps, 1);
    expect(tileScale(tester), 1.0);
    await tester.pumpAndSettle();
    expect(opens, 0);
  });

  testWidgets('reduce motion: no movement, opens at the long press', (
    tester,
  ) async {
    await pump(tester, reduceMotion: true);
    final g = await tester.startGesture(tester.getCenter(row0()));
    await advance(tester, 300);
    expect(tileScale(tester), 1.0);
    await advance(tester, 210);
    expect(opens, 1, reason: 'no 150ms wait');
    await g.up();
    await tester.pumpAndSettle();
    expect(opens, 1);
    expect(tileScale(tester), 1.0);
  });

  testWidgets('a semantics long press still opens', (tester) async {
    await pump(tester);
    final handle = tester.ensureSemantics();
    tester.semantics.longPress(find.semantics.byLabel(RegExp('Row 0')));
    await advance(tester, 200);
    expect(opens, 1);
    await tester.pumpAndSettle();
    handle.dispose();
  });
}
