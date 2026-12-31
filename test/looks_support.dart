// Shared by the tests that draw screens in the app's themes: the real fonts,
// and pictures to look at when SHOTS names a folder.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:expense/home_layout.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/looks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `flutter test --dart-define=SHOTS=<folder>` writes the pictures there.
const kShots = String.fromEnvironment('SHOTS');

Future<void> _load(String family, List<File> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    final bytes = file.readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

/// The app's fonts, the material icons, and Roboto for "Phone font".
Future<void> loadAppFonts() async {
  for (final (family, file) in const [
    ('Google Sans', 'GoogleSans'),
    ('Nunito', 'Nunito'),
    ('Source Serif 4', 'SourceSerif4'),
  ]) {
    await _load(family, [
      for (final weight in const ['Regular', 'Medium', 'SemiBold', 'Bold'])
        File('assets/fonts/$file-$weight.ttf'),
    ]);
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  // Looked up by listing: the names have capitals on Linux (CI), not here.
  final files = dir.listSync().whereType<File>().toList();
  List<File> named(String part) => [
    for (final file in files)
      if (file.path.toLowerCase().contains(part)) file,
  ];
  await _load('Roboto', named('roboto-'));
  await _load('MaterialIcons', named('materialicons-regular.otf'));
}

/// Writes what the [RepaintBoundary] with [key] shows.
Future<void> shoot(WidgetTester tester, Key key, String name) async {
  if (kShots.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: const int.fromEnvironment('SHOTS_SCALE', defaultValue: 1) * 1.0,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$kShots/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

const kPage = Key('page');

/// The default Home with Safe to spend, Budgets and Events switched on, as most
/// layouts saved before those moved to Edit home.
List<HomeSectionSetting> fullerHome() => [
  for (final s in defaultHomeLayout())
    s.copyWith(
      visible:
          s.visible ||
          const {
            HomeSection.safeToSpend,
            HomeSection.budgets,
            HomeSection.events,
          }.contains(s.section),
    ),
];

/// A month like the mock's: rent, food, shopping, an event and a refund. Days
/// past today move to today, so it holds on any date.
Future<ExpenseStore> sampleStore(
  WidgetTester tester, {
  bool entries = true,
  bool everything = false,
  double limit = 35000,
}) async {
  SharedPreferences.setMockInitialValues({});
  // Made on the real clock: its saves would never finish on the test's own.
  late final ExpenseStore store;
  await tester.runAsync(() async {
    store = ExpenseStore();
    await store.load();
    await store.setUserName('Asha');
    if (limit > 0) await store.setMonthlyLimit(limit);
    if (!entries) return;
    await store.setBudget('food', 8000);
    await store.setBudget('shopping', 4000);
    await store.addProject('Pokhara trip', '');
    final event = store.projects.single.id;
    final now = DateTime.now();
    DateTime on(int day) =>
        DateTime(now.year, now.month, math.min(day, now.day), 9, day);
    var n = 0;
    Txn t(
      int day,
      String category,
      double amount,
      String note, {
      String mode = 'cash',
      String type = 'expense',
      String project = '',
      DateTime? date,
    }) => Txn(
      id: 't${n++}',
      type: type,
      amount: amount,
      categoryId: category,
      date: (date ?? on(day)).millisecondsSinceEpoch,
      note: note,
      mode: mode,
      projectId: project,
    );
    store.transactions = [
      t(29, 'food', 1240, 'Groceries'),
      t(29, 'travel', 45, 'Bus home', mode: 'ewallet'),
      t(28, 'bills', 1350, 'Internet', mode: 'bank'),
      t(28, 'refund', 1200, 'Refund, shoes', type: 'income', mode: 'card'),
      t(15, 'shopping', 900, 'Gifts for home', mode: 'card', project: event),
      t(14, 'food', 1530, 'Boat and lunch', project: event),
      t(13, 'food', 1650, 'Lakeside dinner', mode: 'card', project: event),
      t(12, 'travel', 1400, 'Bus to Pokhara', project: event),
      t(10, 'shopping', 3300, 'Shoes'),
      t(6, 'food', 2430, 'Market'),
      t(5, 'travel', 455, 'Taxi'),
      t(4, 'bills', 1550, 'Water'),
      t(2, 'health', 800, 'Pharmacy'),
      t(1, 'salary', 50800, 'Salary', type: 'income', mode: 'bank'),
      t(1, 'rent', 12000, 'Rent', mode: 'bank'),
      for (var i = 0; i < 28; i++)
        t(
          1,
          'food',
          300.0 + 170 * (i * 7 % 11),
          'Before',
          date: DateTime(now.year, now.month - 1, 1 + i, 9),
        ),
    ];
    String iso(DateTime d) => d.toIso8601String().substring(0, 10);
    for (final (name, amount, days) in [
      ('Electricity', 1550.0, 2),
      ('Rent', 12000.0, 3),
      ('Phone', 500.0, 10),
    ]) {
      await store.addBill(
        name: name,
        amount: amount,
        categoryId: name == 'Rent' ? 'rent' : 'bills',
        anchor: iso(DateTime(now.year, now.month, now.day + days)),
        repeat: 'month',
        cal: 'ad',
        mode: 'bank',
        accountId: 'acct_bank',
        remindDays: -1,
      );
    }
    for (final (person, amount, kind) in [
      ('Ravi', 1200.0, 'lent'),
      ('Maya', 500.0, 'borrowed'),
    ]) {
      kind == 'lent'
          ? await store.addLoan(person: person, amount: amount, date: on(3))
          : await store.addBorrow(person: person, amount: amount, date: on(3));
    }
    if (!everything) await store.setHomeLayout(fullerHome());
    if (everything) {
      await store.addGoal(
        name: 'New phone',
        target: 60000,
        targetDate: iso(DateTime(now.year + 1, 6, 28)),
      );
      await store.setHomeLayout([
        for (final s in defaultHomeLayout()) s.copyWith(visible: true),
      ]);
    }
  });
  return store;
}

Widget lookApp(
  ExpenseStore store,
  AppLook look,
  Brightness brightness, {
  bool pureBlack = false,
  double textScale = 1,
  AppFont font = AppFont.google,
  DateTime? now,
  Widget? screen,
}) => ChangeNotifierProvider<ExpenseStore>.value(
  value: store,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(
      null,
      brightness,
      look: look,
      pureBlack: pureBlack,
      font: font,
    ),
    themeAnimationStyle: AnimationStyle.noAnimation,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: true,
        textScaler: TextScaler.linear(textScale),
      ),
      child: RepaintBoundary(key: kPage, child: child),
    ),
    home: Scaffold(
      body:
          screen ??
          HomeScreen(
            onAdd: () {},
            onSeeAll: () {},
            onOpenMonth: (_, _, _) {},
            onOpenOwed: () {},
            now: now == null ? null : () => now,
          ),
    ),
  ),
);

void setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Every piece of text is in the chosen font: a style that forgets it falls
/// back to the phone's own.
void expectFont(WidgetTester tester, String family) {
  for (final box in tester.allRenderObjects.whereType<RenderParagraph>()) {
    void check(InlineSpan span, TextStyle? above) {
      if (span is! TextSpan) return;
      final style = above?.merge(span.style) ?? span.style;
      final text = span.text ?? '';
      if (text.trim().isNotEmpty) {
        expect(
          style?.fontFamily,
          anyOf(family, contains('Icons'), contains('Symbols')),
          reason: '"$text"',
        );
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        check(child, style);
      }
    }

    check(box.text, null);
  }
}
