import 'package:expense/format.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/rolling_amount.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The currency symbol is drawn like the number: same size, weight and colour,
/// same baseline. The cells of one strip share one font size.
void main() {
  tearDown(() => setDisplaySymbol('रू'));

  Widget app(Widget child, {double textScale = 1}) => MaterialApp(
    theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 800),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  Future<void> surface(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// The spans of the amount's RichText: [minus?], symbol, number.
  List<TextStyle?> spanStyles(WidgetTester tester, Finder within) {
    final rich = tester.widget<RichText>(
      find.descendant(of: within, matching: find.byType(RichText)).first,
    );
    final root = rich.text as TextSpan;
    return [for (final c in root.children!.cast<TextSpan>()) c.style];
  }

  testWidgets('symbol and digits share size, weight and colour', (
    tester,
  ) async {
    await surface(tester, 360);
    setDisplaySymbol('A\$');
    const style = TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w700,
      color: Color(0xFF123456),
    );
    await tester.pumpWidget(
      app(
        const RollingAmount(value: 1234.5, digitsStyle: style, negative: true),
      ),
    );
    final styles = spanStyles(tester, find.byType(RollingAmount));
    expect(styles.length, 3, reason: 'minus, symbol, number');
    for (final s in styles) {
      expect(s!.fontSize, 30);
      expect(s.fontWeight, FontWeight.w700);
      expect(s.color, const Color(0xFF123456));
    }
  });

  for (final width in [360.0, 393.0]) {
    for (final symbol in ['रू', 'A\$']) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('strip cells share one size: $symbol $width x$scale', (
          tester,
        ) async {
          await surface(tester, width);
          setDisplaySymbol(symbol);
          Widget strip(List<StatItem> items, {bool masked = false}) => app(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: StatStrip(items: items, masked: masked),
            ),
            textScale: scale,
          );
          const red = Color(0xFFC62828);
          for (final items in [
            [
              const StatItem('Spent', 0, red),
              const StatItem('Income', 950, red),
              const StatItem('Net', 15672704, red, negative: true),
            ],
            [
              const StatItem('Spent', 0, red),
              const StatItem('Income', 5, red),
              const StatItem('Net', 9, red),
            ],
          ]) {
            await tester.pumpWidget(strip(items));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final sizes = <double>{};
            final symbolSizes = <double>{};
            for (final rolling in tester.widgetList<RollingAmount>(
              find.byType(RollingAmount),
            )) {
              sizes.add(rolling.digitsStyle.fontSize!);
            }
            for (var i = 0; i < 3; i++) {
              final amount = find.byType(RollingAmount).at(i);
              for (final s in spanStyles(tester, amount)) {
                symbolSizes.add(s!.fontSize!);
              }
              // Each amount fits inside its own cell, or glides inside it.
              final cell = tester.getSize(amount).width;
              final glides = find.ancestor(
                of: amount,
                matching: find.byKey(const Key('stat-glide')),
              );
              if (glides.evaluate().isEmpty) {
                expect(
                  cell,
                  lessThanOrEqualTo((width - 40 - 2) / 3 - 32 + 0.5),
                );
              } else {
                expect(
                  tester.getSize(glides).width,
                  lessThanOrEqualTo((width - 40 - 2) / 3 - 32 + 0.5),
                );
              }
            }
            expect(sizes.length, 1, reason: 'one shared font size: $sizes');
            expect(symbolSizes, sizes, reason: 'symbol is as big as digits');
            // (The test font is as wide as it is tall, so only tiny amounts fit.)
            if (items.last.value == 9) {
              expect(sizes.single, 16, reason: 'nothing scaled when it fits');
            } else {
              expect(sizes.single, lessThan(16));
              expect(sizes.single, greaterThanOrEqualTo(16 * 0.82 - 0.01));
            }
          }
          // Masked form still works and stays one size.
          await tester.pumpWidget(
            strip([
              const StatItem('Spent', 0, red),
              const StatItem('Income', 950, red),
              const StatItem('Net', 15672704, red),
            ], masked: true),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(RollingAmount), findsNothing);
        });
      }
    }
  }

  testWidgets('a roll does not shift or resize the symbol', (tester) async {
    await surface(tester, 360);
    const red = Color(0xFFC62828);
    Widget strip(double v) => app(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: StatStrip(
          items: [
            StatItem('Spent', v, red),
            const StatItem('Income', 950, red),
            const StatItem('Net', 100, red),
          ],
        ),
      ),
    );
    await tester.pumpWidget(strip(100));
    await tester.pumpAndSettle();
    final first = find.byType(RollingAmount).first;
    final before = tester.getRect(first);
    final sizeBefore = spanStyles(tester, first)[0]!.fontSize;
    await tester.pumpWidget(strip(900));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = tester.getRect(first);
    expect(mid.left, closeTo(before.left, 0.5));
    expect(mid.width, closeTo(before.width, 0.5));
    expect(mid.height, closeTo(before.height, 0.5));
    await tester.pumpAndSettle();
    expect(tester.getRect(first).width, closeTo(before.width, 0.5));
    expect(spanStyles(tester, first)[0]!.fontSize, sizeBefore);
  });

  for (final width in [360.0, 393.0]) {
    testWidgets('Home balance stays clear of the eye at $width', (
      tester,
    ) async {
      await surface(tester, width);
      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await store.load();
      final now = DateTime.now();
      await store.addTransaction(
        type: 'income',
        amount: 98765432.5,
        categoryId: 'other',
        date: DateTime(now.year, now.month, 2),
        note: 'Big',
        mode: 'bank',
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
            home: Scaffold(
              body: HomeScreen(onAdd: () {}, onSync: () async => 'ok'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final balance = find.byType(RollingAmount).first;
      final eye = find.byKey(const Key('home-balance-eye'));
      // Centred on its own line, under the eye's.
      expect(tester.getCenter(balance).dx, closeTo(width / 2, 2));
      expect(
        tester.getRect(balance).top,
        // The 24dp glyph is centred in its larger target.
        greaterThanOrEqualTo(tester.getCenter(eye).dy + 12 - 0.5),
      );
      final styles = spanStyles(tester, balance);
      expect(styles.map((s) => s!.fontSize).toSet().length, 1);
      expect(styles.map((s) => s!.color).toSet().length, 1);
    });
  }
}
