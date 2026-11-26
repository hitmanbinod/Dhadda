import 'package:expense/models.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/account_mode_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The three header glyphs are one painted family, driven only by the store's
/// active book. Custom accounts keep their own icon and are never mapped.
void main() {
  test('predefined modes resolve from the active ledger id only', () {
    expect(accountModeOf(kPersonalLedgerId), AccountMode.personal);
    expect(accountModeOf(kBusinessLedgerId), AccountMode.business);
    expect(accountModeOf('ledger_custom'), isNull);
    expect(accountModeOf(''), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('three glyphs share the theme stroke in ${brightness.name}', (
      tester,
    ) async {
      final expected = brightness == Brightness.dark
          ? AppColors.dark.textSecondary
          : AppColors.light.textSecondary;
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

      for (final mode in AccountMode.values) {
        final finder = find.byKey(Key('account-mode-${mode.name}'));
        expect(finder, findsOneWidget, reason: 'mode $mode');
        final paint = tester.widget<CustomPaint>(finder);
        expect(paint.size, Size.square(DesignTokens.homeSwitchIcon));
        expect((paint.painter as dynamic).color, expected);
      }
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
      expect(find.byIcon(Icons.flight), findsOneWidget);
      expect(find.byIcon(Icons.switch_account_outlined), findsNothing);

      await store.selectAllAccounts();
      await tester.pump();
      expect(find.byKey(const Key('account-mode-all')), findsOneWidget);
      expect(find.byIcon(Icons.flight), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
