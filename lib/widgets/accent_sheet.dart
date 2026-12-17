import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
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
      _picked = Color(store.accent);
      _custom = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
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
          showCancel: false,
          secondary: [
            TextButton(
              key: const Key('accent-custom-cancel'),
              onPressed: () => setState(() => _custom = false),
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Cancel',
                style: AppType.button.copyWith(color: colors.accent),
              ),
            ),
          ],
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
      if (!ExpenseStore.accentChoices.contains(store.accent)) store.accent,
      ...ExpenseStore.accentChoices,
    ];
    return FormSheetShell(
      title: 'Accent colour',
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: true,
        saveKey: const Key('accent-done'),
        showCancel: false,
        onSave: () => Navigator.of(context).pop(),
        secondary: [
          TextButton(
            key: const Key('accent-custom'),
            onPressed: () => _openCustom(store),
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              minimumSize: const Size(Sizes.minTap, Sizes.minTap),
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Custom',
              style: AppType.button.copyWith(color: colors.accent),
            ),
          ),
        ],
      ),

      children: [
        FormColourSwatches(
          keyPrefix: 'accent-swatch',
          choices: choices,
          selected: store.accent,
          labelFor: (c) => ExpenseStore.accentChoices.contains(c)
              ? ExpenseStore.accentName(c)
              : 'Custom colour',
          onSelected: (c) => store.setAccent(c),
        ),
      ],
    );
  }
}
