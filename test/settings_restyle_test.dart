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

/// Settings now mirrors Home: titled cards, tinted icon badges, accent pills
/// and a single account/avatar sheet. Actions themselves stay unchanged.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(noPayApps);

  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Widget shell(ExpenseStore store, LinkEngine engine) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: SettingsScreen(engine: engine),
        ),
      );

  Future<void> pumpAccentRow(
    WidgetTester tester, {
    required bool matchWallpaper,
  }) async {
    tester.view.physicalSize = const Size(420, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    store.materialYou = matchWallpaper;
    store.dynamicSeedArgb = matchWallpaper ? 0xFF112233 : null;
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(shell(store, engine));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-appearance')));
    await tester.pumpAndSettle();
  }

  /// Whether "From theme" is the marked choice.
  bool themeMarked(WidgetTester tester) => tester
      .getSemantics(find.byKey(const Key('accent-from-theme')))
      .flagsCollection
      .isSelected
      .toBoolOrNull()!;

  testWidgets('accent section marks the stored accent when Match wallpaper is off', (
    tester,
  ) async {
    await pumpAccentRow(tester, matchWallpaper: false);
    // Untouched: the theme's own.
    expect(find.text('From theme'), findsOneWidget);
    expect(find.text('Wallpaper'), findsNothing);
    expect(themeMarked(tester), isTrue);
  });

  testWidgets('accent section says Wallpaper and marks none when Match wallpaper is on', (
    tester,
  ) async {
    await pumpAccentRow(tester, matchWallpaper: true);
    expect(find.text('Wallpaper'), findsOneWidget);
    expect(find.text('From theme'), findsNothing);
    expect(themeMarked(tester), isFalse);
  });

  testWidgets('every section uses a titled card with badge rows', (tester) async {
    tester.view.physicalSize = const Size(420, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(shell(store, engine));
    await tester.pumpAndSettle();

    for (final title in [
      'General',
      'Home',
      'Money',
      'Privacy',
      'Data',
      'About',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('Open sync'), findsNothing);
    expect(find.byType(SettingsSectionTitle), findsNWidgets(6));
    expect(find.byKey(const Key('settings-widgets')), findsOneWidget);
    expect(find.byType(SettingsCard), findsWidgets);
    expect(find.byType(SettingsIconBadge), findsWidgets);
    // Calendar toggle and, on the tracking page, SMS mode: accent-bound pills.
    expect(find.byType(PillSegments), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-tracking')));
    await tester.pumpAndSettle();
    expect(find.byType(PillSegments), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account card opens the single avatar customization sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(shell(store, engine));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings-account-card')));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Initial'), findsOneWidget);
    expect(find.text('Character'), findsOneWidget);
    expect(find.text('Emoji'), findsOneWidget);
    expect(find.text('Photo'), findsOneWidget);

    await tester.tap(find.text('Character'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-character-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('avatar-character-2')));
    await tester.tap(find.byKey(const Key('avatar-ring-teal')));
    await tester.tap(find.byKey(const Key('settings-account-save')));
    await tester.pumpAndSettle();
    expect(store.avatarStyle, 'character');
    expect(store.avatarCharacterId, '2');
    expect(store.ringColor, 'teal');
  });
}
