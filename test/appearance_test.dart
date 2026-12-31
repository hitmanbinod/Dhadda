// Settings > Appearance: what it offers, that each choice applies and is
// saved, that an accent chosen before the themes is kept, and that a backup
// carries the look.
import 'dart:convert';

import 'package:expense/screens/appearance_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/looks.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/settings_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'looks_support.dart';

const _page = Key('page');

Future<ExpenseStore> _load([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = ExpenseStore();
  await store.load();
  return store;
}

Map<String, Object> _meta(Map<String, Object?> meta) => {
  'expense_meta_v1': jsonEncode({'deviceId': 'd', ...meta}),
};

/// The same phone, started again.
Future<ExpenseStore> _restart(ExpenseStore store) async {
  await Future<void>.delayed(Duration.zero);
  final again = ExpenseStore();
  await again.load();
  return again;
}

Widget _app(ExpenseStore store) => ChangeNotifierProvider.value(
  value: store,
  child: Consumer<ExpenseStore>(
    builder: (context, store, _) {
      final seed = store.accentSeed;
      ThemeData theme(Brightness b) => AppTheme.build(
        seed == null ? null : Color(seed),
        b,
        look: store.look,
        pureBlack: store.pureBlack,
        font: store.font,
      );
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeMode: store.themeMode == 'light'
            ? ThemeMode.light
            : ThemeMode.dark,
        themeAnimationStyle: AnimationStyle.noAnimation,
        builder: (_, child) => RepaintBoundary(key: _page, child: child),
        home: const AppearanceScreen(),
      );
    },
  ),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(loadAppFonts);

  group('saved', () {
    test('a new phone: Ledger, its own accent, Google Sans, no pure black',
        () async {
      final store = await _load();
      expect(store.look, AppLook.ledger);
      expect(store.accentSeed, isNull);
      expect(store.font, AppFont.google);
      expect(store.pureBlack, isFalse);
    });

    test('every choice survives a restart', () async {
      final store = await _load();
      await store.setLook(AppLook.moss);
      await store.setPureBlack(true);
      await store.setFont(AppFont.serif);
      await store.setAccent(0xFFC2185B);
      final again = await _restart(store);
      expect(again.look, AppLook.moss);
      expect(again.pureBlack, isTrue);
      expect(again.font, AppFont.serif);
      expect(again.accentSeed, 0xFFC2185B);

      await again.setAccentFromTheme();
      expect((await _restart(again)).accentSeed, isNull);
    });

    test('Ocean picked by hand stays Ocean', () async {
      final store = await _load();
      await store.setAccent(kDefaultAccent);
      expect((await _restart(store)).accentSeed, kDefaultAccent);
    });

    test('a theme or font this version does not know falls back', () async {
      final store = await _load(_meta({'look': 'neon', 'font': 'comic'}));
      expect(store.look, AppLook.ledger);
      expect(store.font, AppFont.google);
    });
  });

  group('updating from a version without themes', () {
    test('an accent the user chose is kept', () async {
      final store = await _load(
        _meta({'accent': 0xFF3949AB, 'themeMode': 'dark'}),
      );
      expect(store.accentFromTheme, isFalse);
      expect(store.accentSeed, 0xFF3949AB);
      expect(store.themeMode, 'dark');
    });

    test('the untouched default follows the theme', () async {
      final store = await _load(_meta({'accent': kDefaultAccent}));
      expect(store.accentSeed, isNull);
    });

    test('Match wallpaper stays on', () async {
      final store = await _load(
        _meta({'accent': kDefaultAccent, 'materialYou': true}),
      );
      expect(store.materialYou, isTrue);
      store.dynamicSeedArgb = 0xFF336699;
      expect(store.accentSeed, 0xFF336699);
    });
  });

  group('backup', () {
    Future<String> backup() async {
      final store = await _load();
      await store.setLook(AppLook.plum);
      await store.setPureBlack(true);
      await store.setFont(AppFont.nunito);
      await store.setAccent(0xFF3949AB);
      await store.setThemeMode('light');
      return store.exportJson();
    }

    test('a file import brings the look back', () async {
      final raw = await backup();
      final store = await _load();
      await store.importFilePayload(raw);
      expect(store.look, AppLook.plum);
      expect(store.pureBlack, isTrue);
      expect(store.font, AppFont.nunito);
      expect(store.accentSeed, 0xFF3949AB);
      expect(store.themeMode, 'light');
    });

    test('so does a restore; a peer that syncs does not', () async {
      final raw = await backup();
      final store = await _load();
      await store.importSnapshotString(raw, force: true);
      expect(store.look, AppLook.plum);

      final other = await _load();
      await other.importSnapshotString(raw);
      expect(other.look, AppLook.ledger);
    });

    test('an older backup imports and leaves the look alone', () async {
      final old = jsonDecode(await backup()) as Map<String, dynamic>
        ..remove('appearance');
      final store = await _load();
      await store.setLook(AppLook.tide);
      final message = await store.importFilePayload(jsonEncode(old));
      expect(message, isNot(contains('Could not')));
      expect(store.look, AppLook.tide);
      expect(store.accentSeed, isNull);
    });

    test('odd values in a backup are skipped', () async {
      final raw = jsonDecode(await backup()) as Map<String, dynamic>
        ..['appearance'] = {'look': 7, 'themeMode': 'x', 'accent': 'red'};
      final store = await _load();
      await store.importFilePayload(jsonEncode(raw));
      expect(store.look, AppLook.ledger);
      expect(store.themeMode, 'system');
      expect(store.accentSeed, isNull);
    });
  });

  testWidgets('every choice on the page applies at once', (tester) async {
    _size(tester, const Size(393, 1176));
    final store = await _load();
    store.themeMode = 'dark';
    await tester.pumpWidget(_app(store));
    await tester.pumpAndSettle();
    AppColors colors() =>
        AppColors.of(tester.element(find.byType(AppearanceScreen)));

    expect(find.text('From theme'), findsOneWidget);
    for (final look in AppLook.values) {
      await tester.tap(find.byKey(Key('appearance-theme-${look.id}')));
      await tester.pumpAndSettle();
      expect(store.look, look);
      expect(colors().background, look.dark.background);
    }
    await tester.tap(find.byKey(const Key('appearance-pure-black')));
    await tester.pumpAndSettle();
    expect(store.pureBlack, isTrue);
    expect(colors().background, const Color(0xFF000000));

    for (final font in AppFont.values.reversed) {
      await tester.tap(find.byKey(Key('appearance-font-${font.id}')));
      await tester.pumpAndSettle();
      expect(store.font, font);
      expect(
        DefaultTextStyle.of(tester.element(find.text('Theme'))).style.fontFamily,
        AppTheme.familyOf(font),
      );
    }

    await tester.tap(find.byKey(const Key('appearance-light')));
    await tester.pumpAndSettle();
    expect(colors().background, AppLook.plum.light.background);
    expect(tester.takeException(), isNull);
  });

  testWidgets('accent: a colour of your own, then back to the theme', (
    tester,
  ) async {
    _size(tester, const Size(393, 1176));
    final store = await _load();
    await tester.pumpWidget(_app(store));
    await tester.tap(find.byKey(const Key('accent-swatch-${0xFFC2185B}')));
    await tester.pumpAndSettle();
    expect(store.accentSeed, 0xFFC2185B);
    expect(find.text('From theme'), findsNothing);
    await tester.tap(find.byKey(const Key('accent-from-theme')));
    await tester.pumpAndSettle();
    expect(store.accentSeed, isNull);
    expect(find.text('From theme'), findsOneWidget);
  });

  testWidgets('a custom colour: drawn, typed as a code, used or cancelled', (
    tester,
  ) async {
    _size(tester, const Size(393, 1176));
    final store = await _load();
    await tester.pumpWidget(_app(store));
    Future<void> open() async {
      await tester.tap(find.byKey(const Key('accent-custom')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open();
    await tester.enterText(find.byKey(const Key('colour-code')), '8a2be2');
    await tester.tap(find.byKey(const Key('accent-custom-cancel')));
    await tester.pumpAndSettle();
    expect(store.accentSeed, isNull);

    await open();
    await tester.enterText(find.byKey(const Key('colour-code')), '8a2be2');
    await tester.tap(find.byKey(const Key('accent-custom-done')));
    await tester.pumpAndSettle();
    expect(store.accentSeed, 0xFF8A2BE2);
    expect(find.text('Custom'), findsOneWidget);

    // The shade square: the top right corner is the pure hue.
    await open();
    final shade = tester.getRect(find.byKey(const Key('colour-shade')));
    await tester.tapAt(shade.topRight + const Offset(-1, 1));
    await tester.pump();
    await tester.tap(find.byKey(const Key('accent-custom-done')));
    await tester.pumpAndSettle();
    final hsv = HSVColor.fromColor(Color(store.accentSeed!));
    expect(hsv.saturation, greaterThan(0.98));
    expect(hsv.value, greaterThan(0.98));
    expect(hsv.hue, closeTo(271, 2));
  });

  test('a picked accent is used as picked, and leaves the hero alone', () {
    for (final look in AppLook.values) {
      for (final brightness in Brightness.values) {
        final own = look.colors(brightness);
        for (final seed in const [Color(0xFF8A2BE2), Color(0xFFFFD600)]) {
          final c = AppColors.resolve(
            seed: seed,
            brightness: brightness,
            look: look,
          );
          expect(c.hero, own.hero, reason: look.label);
          expect(c.heroTop, own.heroTop, reason: look.label);
          expect(
            HSLColor.fromColor(c.accent).hue,
            closeTo(HSLColor.fromColor(seed).hue, 3),
            reason: '${look.label} $brightness',
          );
        }
      }
    }
  });

  test('picking an accent turns Match wallpaper off', () async {
    final store = await _load();
    store
      ..materialYou = true
      ..dynamicSeedArgb = 0xFF00FF00;
    await store.setAccent(0xFF8A2BE2);
    expect(store.materialYou, isFalse);
    expect(store.accentSeed, 0xFF8A2BE2);
  });

  testWidgets('Midnight shows Pure black on, and it cannot be turned off', (
    tester,
  ) async {
    _size(tester, const Size(393, 1176));
    final store = await _load();
    store
      ..themeMode = 'dark'
      ..look = AppLook.midnight;
    await tester.pumpWidget(_app(store));
    expect(find.text('Always on in Midnight'), findsOneWidget);
    final row = tester.widget<SettingsSwitchRow>(
      find.ancestor(
        of: find.text('Pure black'),
        matching: find.byType(SettingsSwitchRow),
      ),
    );
    expect(row.value, isTrue);
    expect(row.onChanged, isNull);
    await tester.tap(
      find.byKey(const Key('appearance-pure-black')),
      warnIfMissed: false,
    );
    expect(store.pureBlack, isFalse);
  });

  testWidgets('fits a small phone with large text, in every theme', (
    tester,
  ) async {
    _size(tester, const Size(320, 2400));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await _load();
    for (final look in AppLook.values) {
      store.look = look;
      await tester.pumpWidget(_app(store));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: look.label);
    }
  });

  testWidgets('pictures', (tester) async {
    _size(tester, const Size(393, 1176));
    final store = await _load();
    for (final (look, mode) in const [
      (AppLook.ledger, 'dark'),
      (AppLook.midnight, 'light'),
      (AppLook.graphite, 'dark'),
    ]) {
      store
        ..look = look
        ..themeMode = mode;
      await tester.pumpWidget(_app(store));
      await tester.pumpAndSettle();
      await shoot(tester, _page, 'appearance-${look.id}-$mode');
      await tester.pumpWidget(const SizedBox());
    }
  }, skip: kShots.isEmpty);
}
