import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/icon_tokens.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/account_switcher_sheet.dart';
import 'package:expense/widgets/form/form.dart';
import 'package:expense/widgets/event_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Batch 1 form gates: one sheet, Cancel + pill CTA, shared sections and a
/// live preview. Added for this batch; older suites are left untouched.
void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Future<void> pumpHost(
    WidgetTester tester,
    Future<void> Function(BuildContext) open, {
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open-sheet'),
                onPressed: () => open(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(
    WidgetTester tester, {
    required String title,
    required String cta,
    required FormIconSet iconSet,
    bool note = false,
    bool budget = false,
    bool colour = false,
    bool type = false,
    String colorPrefix = 'category-color',
    String? deleteLabel,
  }) async {
    await pumpHost(
      tester,
      (context) => showFormSheet(
        context,
        title: title,
        namePlaceholder: 'Name',
        iconSet: iconSet,
        cta: cta,
        showNoteField: note,
        showBudgetField: budget,
        showColorPicker: colour,
        colorKeyPrefix: colorPrefix,
        useDefaultLabel: colour ? 'Use default colour' : null,
        onUseDefault: colour ? () {} : null,
        showTypePicker: type,
        typeOptions: const ['cash', 'bank', 'card', 'wallet', 'other'],
        typeKey: type ? const Key('account-type-picker') : null,
        deleteLabel: deleteLabel,
        onDelete: deleteLabel == null ? null : () {},
      ),
    );
  }

  void expectFooter(WidgetTester tester, String cta, {bool hasCancel = true}) {
    if (hasCancel) {
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.byKey(const Key('form-sheet-cancel')), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('form-sheet-cancel')))
            .style
            ?.foregroundColor,
        isNotNull,
      );
    } else {
      expect(find.text('Cancel'), findsNothing);
    }
    final ctaButton = tester.widget<FilledButton>(
      find.byKey(const Key('form-sheet-cta')),
    );
    expect(ctaButton.child, isA<Text>());
    expect((ctaButton.child as Text).data, cta);
  }

  group('shared sheet chrome', () {
    testWidgets('new event is a sheet with Create pill, icon and colour', (
      tester,
    ) async {
      final store = await freshStore();
      await pumpHost(tester, (context) => showNewEventSheet(context, store));

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(FormSheet), findsOneWidget);
      expect(find.text('New event'), findsOneWidget);
      expectFooter(tester, 'Create');
      expect(find.byKey(const Key('form-sheet-note')), findsOneWidget);
      // Events have no emoji storage, so the tab pair is hidden entirely.
      expect(find.text('Icons'), findsNothing);
      expect(find.text('Emoji'), findsNothing);
      expect(find.byKey(const Key('form-preview-tile')), findsOneWidget);
      for (final value in kColorChoices) {
        expect(find.byKey(Key('category-color-$value')), findsOneWidget);
      }
    });

    testWidgets('edit event is a sheet with Save pill, note, icon and colour', (
      tester,
    ) async {
      final store = await freshStore();
      await store.addProject('Trip', 'old note');
      final project = store.projects.single;
      await pumpHost(
        tester,
        (context) => showEditEventDialog(context, store, project),
      );

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Edit event'), findsOneWidget);
      expectFooter(tester, 'Save');
      expect(find.byKey(const Key('form-sheet-note')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('form-sheet-note')))
            .controller!
            .text,
        'old note',
      );
      expect(find.text('Icons'), findsNothing);
      expect(find.text('Emoji'), findsNothing);
      for (final value in kColorChoices) {
        expect(find.byKey(Key('category-color-$value')), findsOneWidget);
      }
    });

    testWidgets('new category sheet has Create pill, icons and 12 colours', (
      tester,
    ) async {
      await openSheet(
        tester,
        title: 'New category',
        cta: 'Create',
        iconSet: FormIconSet.category,
        colour: true,
      );
      expect(find.byType(BottomSheet), findsOneWidget);
      expectFooter(tester, 'Create');
      expect(
        find.byKey(
          Key(
            'form-icon-${upgradeLegacyIcon(kIconChoices.first).codePoint}',
          ),
        ),
        findsOneWidget,
      );
      for (final value in kColorChoices) {
        expect(find.byKey(Key('category-color-$value')), findsOneWidget);
      }
      expect(find.byKey(const Key('form-sheet-budget')), findsNothing);
    });

    testWidgets(
      'edit category sheet has Save, budget, icons, colours, delete',
      (tester) async {
        await openSheet(
          tester,
          title: 'Edit category',
          cta: 'Save',
          iconSet: FormIconSet.category,
          budget: true,
          colour: true,
          deleteLabel: 'Delete',
        );
        expect(find.byType(BottomSheet), findsOneWidget);
        expectFooter(tester, 'Save');
        expect(find.byKey(const Key('form-sheet-budget')), findsOneWidget);
        expect(find.text('Icons'), findsOneWidget);
        for (final value in kColorChoices) {
          expect(find.byKey(Key('category-color-$value')), findsOneWidget);
        }
        expect(find.byKey(const Key('form-sheet-delete')), findsOneWidget);
      },
    );

    testWidgets('payment method sheet has type row, colours and Use default', (
      tester,
    ) async {
      await openSheet(
        tester,
        title: 'New payment method',
        cta: 'Create',
        iconSet: FormIconSet.none,
        colour: true,
        colorPrefix: 'account-color',
        type: true,
      );
      expect(find.byType(BottomSheet), findsOneWidget);
      expectFooter(tester, 'Create');
      expect(find.byKey(const Key('account-type-picker')), findsOneWidget);
      expect(find.text('cash'), findsOneWidget);
      expect(find.text('Use default colour'), findsOneWidget);
      for (final value in kColorChoices) {
        expect(find.byKey(Key('account-color-$value')), findsOneWidget);
      }
      expect(find.text('Icons'), findsNothing);
    });
  });

  group('validation and live preview', () {
    testWidgets('CTA is disabled until valid, and Cancel saves nothing', (
      tester,
    ) async {
      final store = await freshStore();
      await pumpHost(tester, (context) => showNewEventSheet(context, store));
      final cta = find.byKey(const Key('form-sheet-cta'));
      expect(tester.widget<FilledButton>(cta).onPressed, isNull);

      await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Trip');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(cta).onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(FormSheet), findsNothing);
      expect(store.projects, isEmpty);
    });

    testWidgets('a colour swatch retints the preview tile immediately', (
      tester,
    ) async {
      await openSheet(
        tester,
        title: 'New category',
        cta: 'Create',
        iconSet: FormIconSet.category,
        colour: true,
      );
      Color previewColor() {
        final tile = find.descendant(
          of: find.byKey(const Key('form-preview-tile')),
          matching: find.byType(Container),
        );
        return (tester.widget<Container>(tile.first).decoration! as BoxDecoration)
            .color!;
      }
      final before = previewColor();
      await tester.tap(find.byKey(Key('category-color-${kColorChoices[0]}')));
      await tester.pumpAndSettle();
      expect(previewColor(), isNot(before));
    });

    testWidgets('an icon choice changes the preview glyph immediately', (
      tester,
    ) async {
      await openSheet(
        tester,
        title: 'New category',
        cta: 'Create',
        iconSet: FormIconSet.category,
        colour: true,
      );
      IconData previewIcon() =>
          tester.widget<Icon>(find.byKey(const Key('form-preview-icon'))).icon!;
      final before = previewIcon();
      final other = kIconChoices.firstWhere(
        (i) => i.codePoint != before.codePoint,
      );
      final upgraded = upgradeLegacyIcon(other);
      await tester.tap(find.byKey(Key('form-icon-${upgraded.codePoint}')));
      await tester.pumpAndSettle();
      expect(previewIcon(), upgraded);
    });

    testWidgets('shared sections use the Batch 1 geometry', (tester) async {
      await openSheet(
        tester,
        title: 'New category',
        cta: 'Create',
        iconSet: FormIconSet.category,
        colour: true,
      );
      final field = tester.widget<Container>(
        find.ancestor(
          of: find.byKey(const Key('form-sheet-name')),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container && w.constraints?.maxHeight == formFieldHeight,
          ),
        ),
      );
      expect(field.constraints!.maxHeight, 60);
      expect(
        (field.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(14),
      );

      final tile = find.byWidgetPredicate(
        (w) =>
            w is SizedBox &&
            w.width == formIconCell &&
            w.height == formIconCell,
      );
      expect(tile, findsWidgets);
      expect(tester.widget<SizedBox>(tile.first).width, 48);

      final circle = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints?.maxWidth == formSwatchSize &&
            w.constraints?.maxHeight == formSwatchSize,
      );
      expect(circle, findsNWidgets(kColorChoices.length));

      final previewTile = find.descendant(
        of: find.byKey(const Key('form-preview-tile')),
        matching: find.byType(Container),
      );
      final preview = tester.widget<Container>(previewTile.first);
      expect(preview.constraints!.maxWidth, AppIconTileSize.large);
      expect(preview.constraints!.maxHeight, AppIconTileSize.large);
      expect(
        (preview.decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(16),
      );
    });
  });

  group('footer contract', () {
    testWidgets('Cancel and secondary actions sit left of the pill CTA', (
      tester,
    ) async {
      await openSheet(
        tester,
        title: 'Edit category',
        cta: 'Save',
        iconSet: FormIconSet.category,
        budget: true,
        colour: true,
        deleteLabel: 'Delete',
      );
      final colors = AppColors.of(tester.element(find.byType(FormSheet)));
      final cancel = find.byKey(const Key('form-sheet-cancel'));
      final delete = find.byKey(const Key('form-sheet-delete'));
      final useDefault = find.byKey(const Key('form-color-use-default'));
      final cta = find.byKey(const Key('form-sheet-cta'));

      // Secondary actions may wrap on narrow widths, but they always stay in
      // the left region; the filled pill owns the right edge.
      expect(tester.getRect(cancel).right, lessThanOrEqualTo(tester.getRect(cta).left));
      expect(tester.getRect(delete).right, lessThanOrEqualTo(tester.getRect(cta).left));
      expect(
        tester.getRect(useDefault).right,
        lessThanOrEqualTo(tester.getRect(cta).left),
      );

      final cancelText = tester.widget<Text>(
        find.descendant(of: cancel, matching: find.text('Cancel')),
      );
      expect(cancelText.style?.fontWeight, FontWeight.w600);
      expect(cancelText.style?.color, colors.accent);

      final button = tester.widget<FilledButton>(cta);
      expect(
        button.style?.padding?.resolve({}),
        const EdgeInsets.symmetric(vertical: 14, horizontal: 32),
      );
      expect(button.style?.backgroundColor?.resolve({}), colors.accent);
      expect(button.style?.foregroundColor?.resolve({}), colors.onAccent);
      expect(button.style?.shape?.resolve({}), isA<StadiumBorder>());
    });

    testWidgets('edit event Cancel closes without saving', (tester) async {
      final store = await freshStore();
      await store.addProject('Trip', 'old note');
      await pumpHost(
        tester,
        (context) => showEditEventDialog(context, store, store.projects.single),
      );
      await tester.enterText(find.byKey(const Key('form-sheet-name')), '');
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(FormSheet), findsNothing);
      expect(store.projects.single.name, 'Trip');
    });

    testWidgets('event preview follows icon and colour choices', (tester) async {
      final store = await freshStore();
      await pumpHost(tester, (context) => showNewEventSheet(context, store));

      Color previewColor() {
        final tile = find.descendant(
          of: find.byKey(const Key('form-preview-tile')),
          matching: find.byType(Container),
        );
        return (tester.widget<Container>(tile.first).decoration! as BoxDecoration)
            .color!;
      }

      final before = previewColor();
      await tester.tap(
        find.byKey(Key('category-color-${kColorChoices.first}')),
      );
      await tester.pumpAndSettle();
      expect(previewColor(), isNot(before));

      IconData previewIcon() =>
          tester.widget<Icon>(find.byKey(const Key('form-preview-icon'))).icon!;
      final glyph = previewIcon();
      final other = kIconChoices.firstWhere(
        (i) => upgradeLegacyIcon(i).codePoint != glyph.codePoint,
      );
      await tester.tap(
        find.byKey(Key('form-icon-${upgradeLegacyIcon(other).codePoint}')),
      );
      await tester.pumpAndSettle();
      expect(previewIcon(), upgradeLegacyIcon(other));
    });

    testWidgets('unchanged Add account sheet uses the same footer', (
      tester,
    ) async {
      final store = await freshStore();
      await pumpHost(
        tester,
        (context) => showAccountAddSheet(context, store),
      );
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(
        (tester.widget<FilledButton>(find.byKey(const Key('account-new-save')))
                .child! as Text)
            .data,
        'Create',
      );
    });
  });
}
