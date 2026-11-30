import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Light/dark visual record of every Batch 1 form. PNGs are written to
/// `build/visual_checks/forms/` for eyeballing; Edit event, Edit category,
/// New category and Payment method also have committed goldens.
void main() {
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (!dir.existsSync()) return;
    final loader = FontLoader('Roboto');
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.ttf') || f.path.contains('condensed')) continue;
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
    final icons = File('${dir.path}/materialicons-regular.otf');
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons');
      final bytes = await icons.readAsBytes();
      iconLoader.addFont(Future.value(ByteData.view(bytes.buffer)));
      await iconLoader.load();
    }
  });

  Future<void> pumpForm(
    WidgetTester tester,
    Brightness brightness,
    FormSheet form,
  ) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = AppTheme.build(const Color(0xFF009688), brightness);
    final colors = theme.extension<AppColors>()!;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          backgroundColor: colors.background,
          body: Center(
            child: RepaintBoundary(
              key: const Key('form-shot'),
              child: Container(
                width: 420,
                decoration: BoxDecoration(
                  color: colors.surface2,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: form,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    FormSheet form,
  ) async {
    await pumpForm(tester, brightness, form);
    final key = find.byKey(const Key('form-shot'));
    final context = tester.element(key);
    final boundary = context.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = File(
      'build/visual_checks/forms/${name}_${brightness.name}.png',
    );
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(data!.buffer.asUint8List());
  }

  FormSheet editEvent() => FormSheet(
    title: 'Edit event',
    namePlaceholder: 'Event name',
    iconSet: FormIconSet.event,
    cta: 'Save',
    initialName: 'Trip',
    initialIconValue: 'code:${kIconChoices.first.codePoint}',
    showNoteField: true,
    initialNote: 'Weekend away',
    showColorPicker: true,
    initialColorValue: kColorChoices[5],
  );

  FormSheet newEvent() => FormSheet(
    title: 'New event',
    namePlaceholder: 'Event name',
    iconSet: FormIconSet.event,
    cta: 'Create',
    showNoteField: true,
    showColorPicker: true,
    initialColorValue: kColorChoices[5],
  );

  FormSheet newCategory() => FormSheet(
    title: 'New category',
    namePlaceholder: 'Category name',
    iconSet: FormIconSet.category,
    cta: 'Create',
    showColorPicker: true,
  );

  FormSheet editCategory() => FormSheet(
    title: 'Edit category',
    namePlaceholder: 'Category name',
    iconSet: FormIconSet.category,
    cta: 'Save',
    initialName: 'Food',
    initialIconValue: 'code:${kIconChoices.first.codePoint}',
    showBudgetField: true,
    initialBudget: 5000,
    showColorPicker: true,
    initialColorValue: kColorChoices[0],
    onDelete: () {},
  );

  FormSheet paymentMethod() => FormSheet(
    title: 'New payment method',
    namePlaceholder: 'Name',
    iconSet: FormIconSet.none,
    cta: 'Create',
    showTypePicker: true,
    initialType: 'cash',
    typeOptions: const ['cash', 'bank', 'card', 'wallet', 'other'],
    showColorPicker: true,
    useDefaultLabel: 'Use default colour',
    onUseDefault: () {},
  );

  FormSheet accountAdd() => FormSheet(
    title: 'Add account',
    namePlaceholder: 'Account name',
    iconSet: FormIconSet.account,
    cta: 'Create',
  );

  for (final brightness in Brightness.values) {
    testWidgets('forms: edit event ($brightness)', (tester) async {
      await capture(tester, 'edit_event', brightness, editEvent());
    });
    testWidgets('forms: new event ($brightness)', (tester) async {
      await capture(tester, 'new_event', brightness, newEvent());
    });
    testWidgets('forms: new category ($brightness)', (tester) async {
      await capture(tester, 'new_category', brightness, newCategory());
    });
    testWidgets('forms: edit category ($brightness)', (tester) async {
      await capture(tester, 'edit_category', brightness, editCategory());
    });
    testWidgets('forms: payment method ($brightness)', (tester) async {
      await capture(tester, 'payment_method', brightness, paymentMethod());
    });
    testWidgets('forms: unchanged add account ($brightness)', (tester) async {
      await capture(tester, 'account_add', brightness, accountAdd());
    });

    testWidgets('golden: edit event ($brightness)', (tester) async {
      await pumpForm(tester, brightness, editEvent());
      await expectLater(
        find.byKey(const Key('form-shot')),
        matchesGoldenFile('goldens/edit_event_${brightness.name}.png'),
      );
    });
    testWidgets('golden: edit category ($brightness)', (tester) async {
      await pumpForm(tester, brightness, editCategory());
      await expectLater(
        find.byKey(const Key('form-shot')),
        matchesGoldenFile('goldens/edit_category_${brightness.name}.png'),
      );
    });
    testWidgets('golden: new category ($brightness)', (tester) async {
      await pumpForm(tester, brightness, newCategory());
      await expectLater(
        find.byKey(const Key('form-shot')),
        matchesGoldenFile('goldens/new_category_${brightness.name}.png'),
      );
    });
    testWidgets('golden: payment method ($brightness)', (tester) async {
      await pumpForm(tester, brightness, paymentMethod());
      await expectLater(
        find.byKey(const Key('form-shot')),
        matchesGoldenFile('goldens/payment_method_${brightness.name}.png'),
      );
    });
  }
}
