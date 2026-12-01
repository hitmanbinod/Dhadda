import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Light/dark visual record of every Batch 2 form. PNGs are written to
/// `build/visual_checks/forms/`; Lent more and New rule also have goldens.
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
    final boundary = tester
        .element(find.byKey(const Key('form-shot')))
        .findRenderObject()! as RenderRepaintBoundary;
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

  final when = DateTime(2026, 12, 8, 14, 45);

  FormSheet lentMore() => FormSheet(
        title: 'Lent more',
        subtitle: 'Ana',
        namePlaceholder: '',
        iconSet: FormIconSet.none,
        cta: 'Save',
        showNameField: false,
        showAmountField: true,
        showNoteField: true,
        showDateTimeRow: true,
        initialDateTime: when,
      );

  FormSheet repayment() => FormSheet(
        title: 'Repayment',
        subtitle: 'Ana',
        namePlaceholder: '',
        iconSet: FormIconSet.none,
        cta: 'Save',
        showNameField: false,
        showAmountField: true,
        initialAmount: 1000,
        showNoteField: true,
      );

  FormSheet remindMe() => FormSheet(
        title: 'Remind me',
        subtitle: 'Ana',
        namePlaceholder: '',
        iconSet: FormIconSet.none,
        cta: 'Save',
        showNameField: false,
        showSwitchField: true,
        initialSwitchValue: true,
        showDateTimeRow: true,
        initialDateTime: when,
      );

  FormSheet settleUp() => FormSheet(
        title: 'Settle up',
        namePlaceholder: '',
        iconSet: FormIconSet.none,
        cta: 'Save',
        showNameField: false,
        showAmountField: true,
        initialAmount: 10,
        pickers: [
          FormSheetPicker(
            id: 'from',
            label: 'From',
            initialValue: 'you',
            options: const [
              FormSheetPickerOption(
                value: 'you',
                label: 'You',
                icon: Icons.person_outline,
              ),
              FormSheetPickerOption(
                value: 'ana',
                label: 'Ana',
                icon: Icons.person_outline,
              ),
            ],
          ),
          FormSheetPicker(
            id: 'to',
            label: 'To',
            initialValue: 'ana',
            options: const [
              FormSheetPickerOption(
                value: 'you',
                label: 'You',
                icon: Icons.person_outline,
              ),
              FormSheetPickerOption(
                value: 'ana',
                label: 'Ana',
                icon: Icons.person_outline,
              ),
            ],
          ),
        ],
      );

  FormSheet newRule() => FormSheet(
        title: 'New rule',
        namePlaceholder: '',
        nameLabel: 'Note contains',
        initialName: 'chai',
        iconSet: FormIconSet.none,
        cta: 'Create',
        pickers: [
          FormSheetPicker(
            id: 'category',
            label: 'Category',
            initialValue: 'food',
            options: const [
              FormSheetPickerOption(
                value: 'food',
                label: 'Food',
                icon: Icons.restaurant_outlined,
              ),
            ],
          ),
          FormSheetPicker(
            id: 'type',
            label: 'Applies to',
            initialValue: 'any',
            options: const [
              FormSheetPickerOption(
                value: 'any',
                label: 'Any',
                icon: Icons.all_inclusive,
              ),
            ],
          ),
        ],
      );

  FormSheet merge() => FormSheet(
        title: 'Merge',
        subtitle: 'Cash',
        namePlaceholder: '',
        iconSet: FormIconSet.none,
        cta: 'Merge',
        showNameField: false,
        pickers: [
          FormSheetPicker(
            id: 'target',
            label: 'Target method',
            initialValue: 'bank',
            options: const [
              FormSheetPickerOption(
                value: 'bank',
                label: 'Bank',
                icon: Icons.account_balance_outlined,
              ),
            ],
          ),
        ],
      );

  for (final brightness in Brightness.values) {
    testWidgets('forms: lent more ($brightness)', (tester) async {
      await capture(tester, 'lent_more', brightness, lentMore());
    });
    testWidgets('forms: repayment ($brightness)', (tester) async {
      await capture(tester, 'repayment', brightness, repayment());
    });
    testWidgets('forms: remind me ($brightness)', (tester) async {
      await capture(tester, 'remind_me', brightness, remindMe());
    });
    testWidgets('forms: settle up ($brightness)', (tester) async {
      await capture(tester, 'settle_up', brightness, settleUp());
    });
    testWidgets('forms: new rule ($brightness)', (tester) async {
      await capture(tester, 'new_rule', brightness, newRule());
    });
    testWidgets('forms: merge ($brightness)', (tester) async {
      await capture(tester, 'merge', brightness, merge());
    });

    testWidgets('golden: lent more ($brightness)', (tester) async {
      await pumpForm(tester, brightness, lentMore());
      await expectLater(
        find.byKey(const Key('form-shot')),
        matchesGoldenFile('goldens/lent_more_${brightness.name}.png'),
      );
    });
    testWidgets('golden: new rule ($brightness)', (tester) async {
      await pumpForm(tester, brightness, newRule());
      await expectLater(
        find.byKey(const Key('form-shot')),
        matchesGoldenFile('goldens/new_rule_${brightness.name}.png'),
      );
    });
  }
}
