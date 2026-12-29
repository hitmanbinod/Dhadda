import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'form/choice_tile.dart';
import 'form/form_sections.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';

/// Accent colour in the shared form sheet: the app's accent swatches (48dp
/// targets) apply live, "Custom" opens the colour wheel as a second step,
/// "Done" closes.
Future<void> showAccentSheet(BuildContext context) {
  final store = context.read<ExpenseStore>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: const AccentSheet(),
    ),
  );
}

class AccentSheet extends StatefulWidget {
  const AccentSheet({super.key});

  @override
  State<AccentSheet> createState() => _AccentSheetState();
}

class _AccentSheetState extends State<AccentSheet> {
  bool _custom = false;
  Color _picked = Colors.transparent;

  void _openCustom(ExpenseStore store) {
    setState(() {
      _picked = store.accentFromTheme
          ? AppColors.of(context).accent
          : Color(store.accent);
      _custom = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    if (_custom) {
      return FormSheetShell(
        title: 'Custom colour',
        footer: FormSheetFooter(
          cta: 'Done',
          enabled: true,
          saveKey: const Key('accent-custom-done'),
          onSave: () async {
            await store.setAccent(_picked.toARGB32());
            if (context.mounted) Navigator.of(context).pop();
          },
          // Cancel here only steps back; it must not close the sheet.
          leftAction: (
            key: const Key('accent-custom-cancel'),
            label: 'Cancel',
            onPressed: () => setState(() => _custom = false),
          ),
        ),
        children: [
          ColorPicker(
            color: _picked,
            onColorChanged: (c) => _picked = c,
            pickersEnabled: const <ColorPickerType, bool>{
              ColorPickerType.both: false,
              ColorPickerType.primary: false,
              ColorPickerType.accent: false,
              ColorPickerType.bw: false,
              ColorPickerType.custom: false,
              ColorPickerType.customSecondary: false,
              ColorPickerType.wheel: true,
            },
            enableShadesSelection: true,
            showColorCode: true,
          ),
        ],
      );
    }
    final choices = [
      if (!store.accentFromTheme &&
          !ExpenseStore.accentChoices.contains(store.accent))
        store.accent,
      ...ExpenseStore.accentChoices,
    ];
    return FormSheetShell(
      title: 'Accent colour',
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: true,
        saveKey: const Key('accent-done'),
        onSave: () => Navigator.of(context).pop(),
        leftAction: (
          key: const Key('accent-custom'),
          label: 'Custom',
          onPressed: () => _openCustom(store),
        ),
      ),
      children: [
        ChoiceTile(
          key: const Key('accent-from-theme'),
          label: 'From theme',
          icon: AppIcons.palette,
          selected: store.accentFromTheme,
          onTap: store.setAccentFromTheme,
        ),
        const SizedBox(height: Spacing.md),
        FormColourSwatches(
          keyPrefix: 'accent-swatch',
          choices: choices,
          selected: store.accentFromTheme ? 0 : store.accent,
          labelFor: (c) => ExpenseStore.accentChoices.contains(c)
              ? ExpenseStore.accentName(c)
              : 'Custom colour',
          onSelected: (c) => store.setAccent(c),
        ),
      ],
    );
  }
}
