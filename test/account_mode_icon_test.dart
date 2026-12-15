import 'package:expense/models.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/widgets/account_icon.dart';
import 'package:expense/widgets/account_mode_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The three account glyphs are one Material family, driven only by the
/// store's active book. Custom accounts keep their own icon and are never
/// mapped to a built-in mode.
void main() {
  test('predefined modes resolve from the active ledger id only', () {
    expect(accountModeOf(kPersonalLedgerId), AccountMode.personal);
    expect(accountModeOf(kBusinessLedgerId), AccountMode.business);
    expect(accountModeOf('ledger_custom'), isNull);
    expect(accountModeOf(''), isNull);
  });

  test('four icon pages keep stable keys including the reserved defaults', () {
    expect(kAccountIconPages.length, 4);
    for (final page in kAccountIconPages) {
      expect(page.length, 10);
    }
    final keys = kAccountIconChoices.map((e) => e.key).toSet();
    expect(keys.length, 40);
    for (final reserved in [kAccountIconAll, kAccountIconPersonal,
        kAccountIconBusiness]) {
      expect(keys.contains(reserved), isTrue);
    }
    expect(orderedAccountIconKeys(['star']).take(2).toList(),
        ['star', 'wallet']);
    expect(
      accountIconDataForKey(kAccountIconPersonal),
      Icons.person_outline_rounded,
    );
    expect(
      accountIconDataForKey(kAccountIconBusiness),
      Icons.work_outline_rounded,
    );
  });

  const expectedIcons = <AccountMode, IconData>{
    AccountMode.personal: Icons.person_outline_rounded,
    AccountMode.business: Icons.work_outline_rounded,
  };

  for (final brightness in Brightness.values) {
    testWidgets('three glyphs stay neutral in ${brightness.name}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          home: Scaffold(
            body: Center(
              child: Row(
                children: [
                  for (final mode in AccountMode.values) AccountModeIcon(mode),
                ],
              ),
            ),
          ),
        ),
      );

      // Account glyphs never take the accent — only the selected label does.
      final element = tester.element(find.byKey(const Key('account-mode-all')));
      final expected = AppColors.of(element).textSecondary;

      for (final mode in AccountMode.values) {
        final finder = find.byKey(Key('account-mode-${mode.name}'));
        expect(finder, findsOneWidget, reason: 'mode $mode');
        if (mode == AccountMode.all) {
          // All Accounts is our own SVG (tray under two lines), not a font icon.
          final svg = tester.widget<SvgPicture>(
            find.descendant(of: finder, matching: find.byType(SvgPicture)),
          );
          expect(svg.width, Sizes.accountIcon);
          expect(svg.height, Sizes.accountIcon);
          expect(
            svg.bytesLoader,
            isA<SvgAssetLoader>().having(
              (l) => l.assetName,
              'assetName',
              'assets/icons/account_all.svg',
            ),
          );
          expect(
            svg.colorFilter,
            ColorFilter.mode(expected, BlendMode.srcIn),
          );
          expect(
            find.descendant(of: finder, matching: find.byType(Icon)),
            findsNothing,
          );
        } else {
          final icon = tester.widget<Icon>(
            find.descendant(
              of: finder,
              matching: find.byIcon(expectedIcons[mode]!),
            ),
          );
          expect(icon.size, Sizes.accountIcon);
          expect(icon.color, expected);
        }
        final glyph = tester.widget<AccountIcon>(finder);
        expect(glyph.size, Sizes.accountIcon);
      }
      // Only All Accounts is filled; every other glyph is outlined or thin.
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Home switches glyph with the selection, custom keeps its own icon',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await store.load();

      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
            home: Scaffold(body: HomeScreen(onAdd: () {})),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('account-mode-personal')), findsOneWidget);
      expect(find.byKey(const Key('home-account-switch')), findsOneWidget);
      expect(find.byKey(const Key('home-more')), findsOneWidget);
      expect(find.textContaining('· Personal'), findsNothing);

      await store.setCurrentLedger(kBusinessLedgerId);
      await tester.pump();
      expect(find.byKey(const Key('account-mode-business')), findsOneWidget);
      expect(find.byKey(const Key('account-mode-personal')), findsNothing);

      final customId = await store.addLedger(
        'Trip',
        icon: Icons.flight.codePoint,
      );
      await store.setCurrentLedger(customId);
      await tester.pump();
      expect(find.byKey(const Key('account-mode-business')), findsNothing);
      expect(find.byKey(const Key('account-mode-all')), findsNothing);
      // Expanded header + faded collapsed copy render the same bare glyph.
      expect(find.byIcon(Icons.flight), findsNWidgets(2));
      expect(find.byIcon(Icons.switch_account_outlined), findsNothing);

      await store.selectAllAccounts();
      await tester.pump();
      expect(find.byKey(const Key('account-mode-all')), findsOneWidget);
      expect(find.byIcon(Icons.flight), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
