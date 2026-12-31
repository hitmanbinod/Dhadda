// The header is one system: on every main tab the actions are the same size,
// sit on the same two columns, end on the card edge, and do not move or
// shrink when the page scrolls.
import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/profile_avatar.dart';
import 'package:expense/widgets/top_bar_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;

void main() {
  testWidgets('header actions share one size and position on every tab', (
    tester,
  ) async {
    const width = 412.0;
    tester.view.physicalSize = const Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    store.transactions = synthetic(store);
    final now = DateTime.now().millisecondsSinceEpoch;
    store.loans = [
      for (var i = 0; i < 40; i++)
        Loan(
          id: 'l$i',
          person: 'Person $i',
          lent: 1000.0 + i,
          dateLent: now - i * 86400000,
          ledgerId: store.currentLedgerId,
        ),
    ];
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Home's dots stand with their icon on the 20dp card edge, and the avatar
    // ends on it.
    const edge = width - TopBarTokens.horizontalPadding;
    const lastColumn = edge - TopBarTokens.actionVisual / 2;
    const firstColumn =
        lastColumn - TopBarTokens.actionTap - TopBarTokens.avatarGap;
    const dotsColumn = edge - TopBarTokens.actionIcon / 2;

    List<double> actionColumns() {
      final actions = find.byType(TopBarAction).hitTestable();
      return [
        for (var i = 0; i < actions.evaluate().length; i++)
          tester.getCenter(actions.at(i)).dx,
      ]..sort();
    }

    void expectGlyphSizes() {
      final glyphs = find.descendant(
        of: find.byType(TopBarAction).hitTestable(),
        matching: find.byType(Icon),
      );
      for (final glyph in tester.widgetList<Icon>(glyphs)) {
        expect(glyph.size, TopBarTokens.actionIcon);
      }
    }

    for (final hidden in [false, true]) {
      // Home's eye or menu hides amounts; the other tabs then show an eye
      // left of their own action.
      await store.setHideBalance(hidden);
      await tester.pumpAndSettle();
      for (final tab in const ['home', 'history', 'insights', 'ledger']) {
        await tester.tap(find.byKey(Key('nav-$tab')));
        await tester.pumpAndSettle();
        for (final collapsed in [false, true]) {
          if (!collapsed) {
            // A tab keeps its scroll from the previous pass: back to the top.
            await tester.dragFrom(
              const Offset(width / 2, 400),
              const Offset(0, 1500),
            );
            await tester.pumpAndSettle();
          }
          if (collapsed) {
            await tester.dragFrom(
              const Offset(width / 2, 600),
              const Offset(0, -500),
            );
            await tester.pumpAndSettle();
          }
          final where = '$tab collapsed=$collapsed hidden=$hidden';
          // Home's account switch is 48dp from the 3 dots at rest, and in the
          // other tabs' column once they give way to the avatar (below). The other tabs have
          // their own action beside the avatar, and while amounts are hidden
          // the eye 48dp left of it.
          expect(
            actionColumns(),
            tab == 'home'
                ? [
                    if (collapsed)
                      firstColumn
                    else
                      dotsColumn - TopBarTokens.actionTap,
                    if (!collapsed) dotsColumn,
                  ]
                : hidden
                ? [firstColumn - TopBarTokens.actionTap, firstColumn]
                : [firstColumn],
            reason: where,
          );
          expectGlyphSizes();
          // The title stands on the buttons' line, but for Home's month at
          // rest: that is under the greeting's row.
          final title = tab == 'home'
              ? find.byKey(const Key('home-month-title'))
              : find.descendant(
                  of: find.byType(CollapsingTopBar),
                  matching: find.text(
                    const {
                      'history': 'History',
                      'insights': 'Insights',
                      'ledger': 'Ledger',
                    }[tab]!,
                  ),
                );
          // The large titles start a little left, so their letters do not.
          final outdent = tab == 'home' || collapsed
              ? 0
              : TopBarTokens.titleOutdent;
          expect(
            tester.getRect(title).left,
            // The test font is wide: a long title is shrunk, and this with it.
            inInclusiveRange(20 - outdent - 0.01, 20.01),
            reason: where,
          );
          expect(
            tester.getCenter(title).dy -
                tester
                    .getCenter(find.byType(TopBarAction).hitTestable().last)
                    .dy,
            closeTo(tab == 'home' && !collapsed ? 50 : 0, 1),
            reason: where,
          );
          if (tab == 'home' && !collapsed) {
            // Both sides end on the 20dp edges.
            final own = tester.getRect(
              find
                  .descendant(
                    of: find.byKey(const Key('home-profile')),
                    matching: find.byType(ProfileAvatar),
                  )
                  .hitTestable(),
            );
            expect(own.left, TopBarTokens.horizontalPadding);
            expect(own.width, DesignTokens.homeAvatar);
            continue;
          }
          if (hidden && tab != 'home') {
            expect(
              tester.getCenter(find.byTooltip('Show amounts')).dx,
              firstColumn - TopBarTokens.actionTap,
              reason: where,
            );
          }
          final avatar = tester.getRect(
            find
                .descendant(
                  of: find.byType(AccountAvatarButton),
                  matching: find.byType(ProfileAvatar),
                )
                .hitTestable(),
          );
          expect(avatar.width, DesignTokens.homeAvatar, reason: where);
          expect(avatar.right, edge, reason: where);
        }
      }
    }

    // Plan, a pushed page: its "+" ends on the card edge, its account sits
    // 48dp left of it and the eye before that, scrolled or not.
    await tester.tap(find.byKey(const Key('nav-home')));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(width / 2, 400), const Offset(0, 1500));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    for (final hidden in [true, false]) {
      await store.setHideBalance(hidden);
      await tester.pumpAndSettle();
      for (final drag in const [0.0, -300.0]) {
        await tester.dragFrom(const Offset(width / 2, 600), Offset(0, drag));
        await tester.pumpAndSettle();
        expect(actionColumns(), [
          width - dotsColumn, // back mirrors the last icon
          if (hidden) dotsColumn - 2 * TopBarTokens.actionTap,
          dotsColumn - TopBarTokens.actionTap,
          dotsColumn,
        ], reason: 'plan hidden=$hidden drag=$drag');
        expectGlyphSizes();
      }
    }
  });
}
