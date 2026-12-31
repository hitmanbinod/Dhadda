import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/category_emoji.dart';
import 'package:expense/widgets/account_icon.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const seed = Color(0xFF009688);

  Future<void> pumpSheet(
    WidgetTester tester, {
    required FormIconSet iconSet,
    String? initialIconValue,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(seed, Brightness.dark),
        home: Scaffold(
          body: FormSheet(
            title: 'Sheet',
            namePlaceholder: 'Name',
            iconSet: iconSet,
            cta: 'Save',
            initialName: 'Probe',
            initialIconValue: initialIconValue,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the event sheet has no Emoji tab; category and account keep it',
    (tester) async {
      await pumpSheet(tester, iconSet: FormIconSet.event);
      expect(find.text('Emoji'), findsNothing);
      expect(find.text('Icons'), findsNothing);

      await pumpSheet(tester, iconSet: FormIconSet.category);
      expect(find.text('Emoji'), findsOneWidget);

      await pumpSheet(tester, iconSet: FormIconSet.account);
      expect(find.text('Emoji'), findsOneWidget);
    },
  );

  testWidgets('Emoji tab keeps the selected icon until an emoji is picked', (
    tester,
  ) async {
    final icon = kCategoryIconPages[1][3];
    await pumpSheet(
      tester,
      iconSet: FormIconSet.category,
      initialIconValue: 'code:${icon.codePoint}',
    );
    expect(
      tester.widget<Icon>(find.byKey(const Key('form-preview-icon'))).icon,
      renderIcon(icon),
    );

    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Icon>(find.byKey(const Key('form-preview-icon'))).icon,
      renderIcon(icon),
    );
  });

  testWidgets('Home By category honours the stored category emoji', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    CategoryEmoji.values['food'] = '🚀';
    addTearDown(() => CategoryEmoji.values.remove('food'));
    await store.addTransaction(
      type: 'expense',
      amount: 100,
      categoryId: 'food',
      date: DateTime(2026, 12, 10, 12),
      note: 'Lunch',
      mode: 'cash',
    );
    // Tall enough that Recent, under the Safe to spend card, is built.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(seed, Brightness.dark),
          home: Scaffold(
            body: HomeScreen(onAdd: () {}, onSync: () async => ''),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // One emoji in the By-category slice, one in the Recent row.
    expect(find.text('🚀'), findsAtLeastNWidgets(2));
  });

  testWidgets('details render the event and account glyphs', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final eventIcon = kCategoryIconPages[1][3];
    final projectId = await store.addProject('Trip', '');
    await store.updateProject(projectId, icon: eventIcon.codePoint);
    await store.addTransaction(
      type: 'expense',
      amount: 100,
      categoryId: 'food',
      date: DateTime(2026, 12, 10, 12),
      note: 'Lunch',
      mode: 'cash',
      projectId: projectId,
    );
    final txn = store.transactions.first;
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(seed, Brightness.dark),
          home: EntryDetailsScreen(store: store, txn: txn),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AccountIcon), findsWidgets);
    expect(find.byIcon(renderIcon(eventIcon)), findsOneWidget);
    expect(store.projectOf(projectId).icon, eventIcon.codePoint);
  });
}
