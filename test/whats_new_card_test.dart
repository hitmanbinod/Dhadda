import 'dart:ui' show ImageFilter;

import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/looks.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/version.dart';
import 'package:expense/whats_new.dart';
import 'package:expense/widgets/glass_surface.dart';
import 'package:expense/widgets/notice_card.dart';
import 'package:expense/widgets/whats_new_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    String version = '1.10.0',
    bool reduce = false,
    VoidCallback? onSeeAll,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showWhatsNewSheet(
                context,
                version: version,
                items: whatsNewFor(version)!,
                onSeeAll: onSeeAll,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
  }

  testWidgets('1.10.0 card: title, subtitle, three rows, hero', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.10"), findsOneWidget);
    expect(find.text('Dhadda is up to date.'), findsOneWidget);
    // The hero's Home phone repeats the first highlight's title.
    expect(find.text('Safe to spend'), findsNWidgets(2));
    expect(find.text('Bills and goals'), findsOneWidget);
    expect(find.text('New Insights'), findsOneWidget);
    // The segment in both Plan phones.
    expect(find.text('Bills'), findsNWidgets(2));
    expect(find.text('Goals'), findsNWidgets(2));
    // The Bills phone's three rows end in a pill.
    expect(find.text('Pay'), findsNWidgets(3));
    expect(find.text('रू 1,240 / day'), findsOneWidget);
    expect(find.text('See all changes'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the card moves as one picture, and is live at rest', (
    tester,
  ) async {
    final picture = find.descendant(
      of: find.byType(NoticeCard),
      matching: find.byType(SnapshotWidget),
    );
    bool moving() =>
        tester.widget<SnapshotWidget>(picture).controller.allowSnapshotting;
    await open(tester);
    expect(moving(), isTrue);
    // A slow first frame: the card still starts from nothing.
    await tester.pump(const Duration(milliseconds: 120));
    expect(picture, isNot(paints..drawImageRect()));
    await tester.pump(const Duration(milliseconds: 40));
    expect(picture, paints..drawImageRect());
    await tester.pumpAndSettle();
    expect(moving(), isFalse);
    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(moving(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(NoticeCard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1.11.0 card: three rows, hero', (tester) async {
    await open(tester, version: '1.11.0');
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.11"), findsOneWidget);
    expect(find.text('Check before adding'), findsOneWidget);
    expect(find.text('Your own money'), findsOneWidget);
    expect(find.text('Fewer mistakes'), findsOneWidget);
    expect(find.text('From SMS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1.12.0 card: three rows, hero', (tester) async {
    await open(tester, version: '1.12.0');
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.12"), findsOneWidget);
    expect(find.text('Select several entries'), findsOneWidget);
    expect(find.text('Change them together'), findsOneWidget);
    expect(find.text('Add to a group'), findsOneWidget);
    expect(find.text('3 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1.12.1 card: three rows, hero', (tester) async {
    await open(tester, version: '1.12.1');
    await tester.pumpAndSettle();
    expect(find.text('Stays open'), findsOneWidget);
    expect(find.text('Select several entries'), findsOneWidget);
    expect(find.text('Change them together'), findsOneWidget);
    expect(find.text('3 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1.13.0 card: three rows, hero', (tester) async {
    await open(tester, version: '1.13.0');
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.13"), findsOneWidget);
    expect(find.text('Import a statement'), findsOneWidget);
    expect(find.text('See the original SMS'), findsOneWidget);
    expect(find.text('Tap your totals'), findsOneWidget);
    expect(find.text('From eSewa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('is the small card, not the old wide one', (tester) async {
    await open(tester, version: '1.14.0');
    await tester.pumpAndSettle();
    final card = find.descendant(
      of: find.byType(NoticeCard),
      matching: find.byType(Material),
    );
    expect(tester.getSize(card.first).width, 270);
    expect(tester.getSize(find.byKey(const Key('whats-new-done'))).height, 48);
  });

  // The card must say what is new in the version being shipped.
  test('the shipped version has its own notes', () {
    expect(latestWhatsNewVersion, kAppVersion);
  });

  testWidgets('glass at rest, solid while opening or closing', (tester) async {
    // The first glass in a run starts flat, for the launch: let that pass.
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pump();
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(BackdropFilter), findsNothing);
    }
    await tester.pumpAndSettle();
    final blur = find.descendant(
      of: find.byType(NoticeCard),
      matching: find.byType(BackdropFilter),
    );
    expect(blur, findsOneWidget);
    // Only the card blurs, never the whole screen.
    expect(tester.getSize(blur), tester.getSize(find.byType(GlassSurface)));
    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.10"), findsNothing);
  });

  testWidgets('the glass comes in at one strength, on the same content', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final title = find.text("What's new in 1.10");
    final built = tester.widget(title);
    final blurs = <ImageFilter?>{};
    while (tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final blur in tester.widgetList<BackdropFilter>(
        find.byType(BackdropFilter),
      )) {
        blurs.add(blur.filter);
      }
    }
    expect(blurs, {
      ImageFilter.blur(
        sigmaX: DesignTokens.navBlur,
        sigmaY: DesignTokens.navBlur,
      ),
    });
    expect(tester.widget(title), same(built), reason: 'built once');
  });

  testWidgets('light glass is firmer than the bottom bar', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    final glass = tester.widget<GlassSurface>(find.byType(GlassSurface));
    expect(glass.blur, DesignTokens.navBlur);
    expect(glass.glassAlpha, DesignTokens.noticeLightFillAlpha);
  });

  test('grey text reads on light glass over the balance card', () {
    for (final look in AppLook.values) {
      final c = look.colors(Brightness.light);
      for (final behind in [c.heroTop, c.hero, c.background, c.accent]) {
        final dimmed = Color.alphaBlend(
          Colors.black.withValues(alpha: DesignTokens.noticeScrimAlpha),
          behind,
        );
        final glass = Color.alphaBlend(
          c.card.withValues(alpha: DesignTokens.noticeLightFillAlpha),
          dimmed,
        );
        expect(
          contrastRatio(c.textSecondary, glass),
          greaterThanOrEqualTo(4.5),
          reason: look.name,
        );
      }
    }
  });

  testWidgets('dark theme renders', (tester) async {
    await open(tester, brightness: Brightness.dark);
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.10"), findsOneWidget);
  });

  testWidgets('Got it closes', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.10"), findsNothing);
  });

  testWidgets('See all changes closes and calls back', (tester) async {
    var called = 0;
    await open(tester, onSeeAll: () => called++);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('whats-new-all')));
    await tester.pumpAndSettle();
    expect(called, 1);
    expect(find.text("What's new in 1.10"), findsNothing);
  });

  testWidgets('reduced motion shows the final state at once', (tester) async {
    await open(tester, reduce: true);
    expect(find.text("What's new in 1.10"), findsOneWidget);
    expect(find.text('रू 1,240 / day'), findsOneWidget);
    // The live card, not a picture still on its way in.
    final card = tester.widget<SnapshotWidget>(
      find.ancestor(
        of: find.text('Due dates, reminders and money put aside.'),
        matching: find.byType(SnapshotWidget),
      ),
    );
    expect(card.controller.allowSnapshotting, isFalse);
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a version without a hero omits the panel', (tester) async {
    await open(tester, version: '1.9.0');
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.9"), findsOneWidget);
    expect(find.text('Salary'), findsNothing);
    expect(find.text('Hide amounts everywhere'), findsOneWidget);
  });
}
