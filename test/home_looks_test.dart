// Home in every theme: each card and state is drawn in dark, light and pure
// black, at normal and large text, and must neither overflow nor throw.
import 'package:expense/screens/edit_home_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/looks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'looks_support.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final look in AppLook.values) {
    testWidgets('${look.label}: every card, dark, light and pure black', (
      tester,
    ) async {
      setSize(tester, const Size(393, 4300));
      final store = await sampleStore(tester, everything: true);
      for (final (name, brightness, black) in [
        ('dark', Brightness.dark, false),
        ('light', Brightness.light, false),
        ('black', Brightness.dark, true),
      ]) {
        await tester.pumpWidget(
          lookApp(store, look, brightness, pureBlack: black),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expectFont(tester, 'Google Sans');
        await shoot(tester, kPage, 'home-${look.id}-$name');
      }
      // Large text, on a narrow phone.
      setSize(tester, const Size(360, 6000));
      await tester.pumpWidget(
        lookApp(store, look, Brightness.dark, textScale: 1.6),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await shoot(tester, kPage, 'home-${look.id}-large');
    });
  }

  testWidgets('other states: review, picked, bar, event, over, blank', (
    tester,
  ) async {
    setSize(tester, const Size(393, 2500));
    var store = await sampleStore(tester, limit: 20000);
    final now = DateTime.now();
    await tester.pumpWidget(
      lookApp(
        store,
        AppLook.ledger,
        Brightness.dark,
        now: DateTime(now.year, now.month, 2),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-review-card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-cat-food')));
    await tester.tap(find.text('Pokhara trip'));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'states-picked');
    await tester.runAsync(() => store.setHomeRing(false));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'states-bar');
    expect(tester.takeException(), isNull);

    setSize(tester, const Size(393, 852));
    await tester.pumpWidget(const SizedBox());
    store = await sampleStore(tester, entries: false, limit: 0);
    await tester.pumpWidget(lookApp(store, AppLook.ledger, Brightness.dark));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-first-use')), findsOneWidget);
    await shoot(tester, kPage, 'states-first');
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolled header and an open calendar', (tester) async {
    setSize(tester, const Size(393, 852));
    final store = await sampleStore(tester, everything: true);
    await tester.pumpWidget(lookApp(store, AppLook.ledger, Brightness.dark));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'scrolled');
    await tester.scrollUntilVisible(
      find.byKey(const Key('home-calendar')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-calendar')));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'calendar-open');
    expect(tester.takeException(), isNull);
  });

  // The tabs that keep their layout take the theme's colours, corners and font.
  for (final (look, font) in [
    (AppLook.graphite, AppFont.google),
    (AppLook.plum, AppFont.serif),
    (AppLook.midnight, AppFont.nunito),
  ]) {
    testWidgets('the other screens in ${look.label}, ${font.label}', (
      tester,
    ) async {
      setSize(tester, const Size(393, 1600));
      final store = await sampleStore(tester);
      final engine = LinkEngine(store);
      addTearDown(engine.stop);
      for (final (name, screen) in <(String, Widget)>[
        ('history', HistoryScreen(onAdd: () {})),
        ('insights', InsightsScreen(onAdd: () {})),
        ('ledger', const LentScreen()),
        ('plan', const PlanScreen()),
        ('settings', SettingsScreen(engine: engine)),
        ('edit-home', const EditHomeScreen()),
      ]) {
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            lookApp(store, look, brightness, font: font, screen: screen),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: name);
          expectFont(tester, font.family!);
          await shoot(tester, kPage, '$name-${look.id}-${brightness.name}');
        }
      }
    });
  }
}
