// Where Delete lives: a sheet's footer is one text action on the left edge and
// the pill on the right edge; the trash sits on the title row; the loan card's
// round trash ends on the card's inset.
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/widgets/app_icon.dart';
import 'package:expense/widgets/form/form.dart';
import 'package:expense/widgets/tonal_pill_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final theme = AppTheme.build(const Color(0xFF009688), Brightness.light);

  Future<void> openSheet(
    WidgetTester tester, {
    required String title,
    VoidCallback? onDelete,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const Key('open'),
              onPressed: () => showFormSheet(
                context,
                title: title,
                namePlaceholder: 'Name',
                iconSet: FormIconSet.none,
                cta: 'Save',
                showColorPicker: true,
                onUseDefault: () {},
                onDelete: onDelete,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
  }

  testWidgets('footer, title row and heading end on the sheet edges', (
    tester,
  ) async {
    await openSheet(tester, title: 'Edit rule');
    final plainTitle = tester.getRect(find.text('Edit rule'));

    await openSheet(tester, title: 'Edit rule', onDelete: () {});
    final title = tester.getRect(find.text('Edit rule'));
    final field = tester.getRect(
      find.ancestor(
        of: find.byType(FormSheetField),
        matching: find.byType(Row),
      ).first,
    );
    final delete = find.byKey(const Key('form-sheet-delete'));
    final glyph = tester.getRect(
      find.descendant(of: delete, matching: find.byType(AppIcon)),
    );
    final cancel = find.byKey(const Key('form-sheet-cancel'));

    expect(title.top, plainTitle.top);
    expect(glyph.center.dy, moreOrLessEquals(title.center.dy, epsilon: 1));
    expect(glyph.right, moreOrLessEquals(field.right, epsilon: 0.5));
    expect(tester.getRect(find.text('Cancel')).left, title.left);
    expect(tester.getRect(find.text('Use default')).right, field.right);
    expect(
      tester.getRect(find.byKey(const Key('form-sheet-cta'))).right,
      field.right,
    );
    for (final target in [
      delete,
      cancel,
      find.byKey(const Key('form-color-use-default')),
    ]) {
      expect(tester.getSize(target).width, greaterThanOrEqualTo(Sizes.minTap));
      expect(tester.getSize(target).height, greaterThanOrEqualTo(Sizes.minTap));
    }
  });

  testWidgets('a long title ellipsizes beside the trash at 2x text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const long = 'A very long sheet title that cannot fit on one line';
    await openSheet(tester, title: long, onDelete: () {});
    expect(
      tester.getRect(find.text(long)).right,
      lessThan(
        tester.getRect(find.byKey(const Key('form-sheet-delete'))).left,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('loan card trash is a round button on the card inset', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.addLoan(person: 'Ana', amount: 500, date: DateTime.now());
    final id = store.loans.single.id;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: theme,
          home: const Scaffold(body: LentScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('loan-header-$id')));
    await tester.pumpAndSettle();

    final bin = find.byKey(Key('loan-delete-$id'));
    // The painted circle is the button's Material, inside the 48dp target.
    final circle = tester.getRect(
      find.descendant(of: bin, matching: find.byType(Material)),
    );
    final card = tester.getRect(
      find.ancestor(of: bin, matching: find.byType(Material)).first,
    );
    // The painted pill, also inside a 48dp target.
    final pills = find.descendant(
      of: find.byType(TonalPillButton),
      matching: find.byType(Material),
    );
    final first = tester.getRect(pills.at(0));
    final second = tester.getRect(pills.at(1));

    expect(circle.height, first.height);
    expect(circle.width, circle.height);
    expect(card.right - circle.right, Spacing.cardInset);
    expect(first.left - card.left, Spacing.cardInset);
    expect(second.left - first.right, Spacing.sm);
    expect(circle.left - second.right, Spacing.sm);
    expect(first.width, second.width);
    expect(tester.getSize(bin).width, greaterThanOrEqualTo(Sizes.minTap));
    expect(tester.getSize(bin).height, greaterThanOrEqualTo(Sizes.minTap));
  });
}
