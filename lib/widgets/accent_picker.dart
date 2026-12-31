import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/looks.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'colour_picker.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';

/// The accent colours, in Settings > Appearance: the theme's own first, the
/// app's list, and the user's own last. A tap applies at once.
class AccentPicker extends StatelessWidget {
  const AccentPicker({super.key, required this.store});

  final ExpenseStore store;

  static const int _columns = 6;

  /// What the card's title says beside it.
  static String nameOf(ExpenseStore store) =>
      store.materialYou && store.dynamicSeedArgb != null
      ? 'Wallpaper'
      : store.accentFromTheme
      ? 'From theme'
      : ExpenseStore.accentName(store.accent);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final own = store.look.colors(Theme.of(context).brightness);
    // With the wallpaper's colour in use none of these is the one shown.
    final wallpaper = store.materialYou && store.dynamicSeedArgb != null;
    final picked = !wallpaper && !store.accentFromTheme;
    final custom = picked && !ExpenseStore.accentNames.containsKey(store.accent);
    final cells = [
      _Swatch(
        key: const Key('accent-from-theme'),
        label: 'From theme',
        fill: own.accent,
        glyph: AppIcons.palette,
        glyphColor: own.onAccent,
        selected: !wallpaper && store.accentFromTheme,
        ring: colors.accent,
        onTap: store.setAccentFromTheme,
      ),
      for (final c in ExpenseStore.accentChoices)
        _Swatch(
          key: Key('accent-swatch-$c'),
          label: ExpenseStore.accentName(c),
          fill: Color(c),
          selected: picked && store.accent == c,
          ring: colors.accent,
          onTap: () => store.setAccent(c),
        ),
      _Swatch(
        key: const Key('accent-custom'),
        label: 'Custom colour',
        fill: custom ? Color(store.accent) : null,
        glyph: custom ? AppIcons.edit : AppIcons.add,
        glyphColor: custom
            ? (ThemeData.estimateBrightnessForColor(Color(store.accent)) ==
                      Brightness.dark
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFF14171A))
            : colors.textPrimary,
        selected: custom,
        ring: colors.accent,
        onTap: () => showCustomAccentSheet(context),
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // One column fewer on a small phone keeps every target 48dp.
        final columns = box.maxWidth < _columns * Sizes.minTap
            ? _columns - 1
            : _columns;
        return Column(
          children: [
            for (var row = 0; row < cells.length; row += columns)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = row; i < row + columns; i++)
                    i < cells.length
                        ? cells[i]
                        : const SizedBox.square(dimension: Sizes.minTap),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// A 48dp target round a 32dp colour; the one in use has a ring.
class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.label,
    required this.fill,
    required this.selected,
    required this.ring,
    required this.onTap,
    this.glyph,
    this.glyphColor,
  });

  final String label;

  /// Null draws the colour wheel's hues: any colour.
  final Color? fill;
  final bool selected;
  final Color ring;
  final IconData? glyph;
  final Color? glyphColor;
  final VoidCallback onTap;

  static const double _size = 32;
  static const double _ringSize = 42;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: InkResponse(
      radius: Sizes.minTap / 2,
      onTap: () {
        Haptics.selection();
        onTap();
      },
      child: SizedBox.square(
        dimension: Sizes.minTap,
        child: Center(
          child: Container(
            width: _ringSize,
            height: _ringSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: selected ? Border.all(color: ring, width: 2) : null,
            ),
            child: fill == null
                ? _any(context)
                : Container(
                    width: _size,
                    height: _size,
                    decoration: BoxDecoration(
                      color: fill,
                      shape: BoxShape.circle,
                    ),
                    child: glyph == null
                        ? null
                        : Icon(glyph, size: 18, color: glyphColor),
                  ),
          ),
        ),
      ),
    ),
  );

  /// The hues as a ring, open in the middle for the plus.
  Widget _any(BuildContext context) => Container(
    width: _size,
    height: _size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(
        colors: [
          for (var hue = 0; hue <= 360; hue += 60)
            HSLColor.fromAHSL(1, hue % 360, 0.7, 0.55).toColor(),
        ],
      ),
    ),
    child: Container(
      width: _size - 8,
      height: _size - 8,
      decoration: BoxDecoration(
        color: AppColors.of(context).card,
        shape: BoxShape.circle,
      ),
      child: Icon(glyph, size: 18, color: glyphColor),
    ),
  );
}

/// Any colour, with the app as it will look in it.
Future<void> showCustomAccentSheet(BuildContext context) {
  final store = context.read<ExpenseStore>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: CustomAccentSheet(start: AppColors.of(context).accent),
    ),
  );
}

class CustomAccentSheet extends StatefulWidget {
  const CustomAccentSheet({super.key, required this.start});

  /// Where the wheel stands while no colour of the user's own is set.
  final Color start;

  @override
  State<CustomAccentSheet> createState() => _CustomAccentSheetState();
}

class _CustomAccentSheetState extends State<CustomAccentSheet> {
  late final ValueNotifier<Color> _picked;

  @override
  void initState() {
    super.initState();
    final store = context.read<ExpenseStore>();
    _picked = ValueNotifier(
      store.accentFromTheme ? widget.start : Color(store.accent),
    );
  }

  @override
  void dispose() {
    _picked.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<ExpenseStore>();
    final colors = AppColors.of(context);
    return FormSheetShell(
      title: 'Custom colour',
      footer: FormSheetFooter(
        cta: 'Use colour',
        enabled: true,
        saveKey: const Key('accent-custom-done'),
        onSave: () async {
          await store.setAccent(_picked.value.toARGB32());
          if (context.mounted) Navigator.of(context).pop();
        },
        leftAction: (
          key: const Key('accent-custom-cancel'),
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      children: [
        ValueListenableBuilder(
          valueListenable: _picked,
          builder: (context, picked, _) => Row(
            children: [
              for (final brightness in Brightness.values.reversed) ...[
                if (brightness == Brightness.dark)
                  const SizedBox(width: Spacing.md),
                Expanded(
                  child: _Preview(
                    look: store.look,
                    seed: picked,
                    brightness: brightness,
                    pureBlack: store.pureBlack,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Text(
          'Where text needs it, Dhadda uses a slightly lighter or darker shade.',
          style: AppType.caption.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: Spacing.lg),
        ColourPicker(
          start: _picked.value,
          onChanged: (c) => _picked.value = c,
        ),
      ],
    );
  }
}

/// A small card in [brightness], with a button, a link and a bar in [seed].
class _Preview extends StatelessWidget {
  const _Preview({
    required this.look,
    required this.seed,
    required this.brightness,
    required this.pureBlack,
  });

  final AppLook look;
  final Color seed;
  final Brightness brightness;
  final bool pureBlack;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.resolve(
      seed: seed,
      brightness: brightness,
      look: look,
      pureBlack: pureBlack,
    );
    final light = brightness == Brightness.light;
    return Semantics(
      label: light ? 'In light' : 'In dark',
      excludeSemantics: true,
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: look.shape.innerRadius,
          border: Border.all(color: AppColors.of(context).hairline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                light ? 'Light' : 'Dark',
                style: AppType.label.copyWith(
                  color: colors.accent,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.accent,
                shape: BoxShape.circle,
              ),
              child: Icon(AppIcons.add, size: 22, color: colors.onAccent),
            ),
          ],
        ),
      ),
    );
  }
}
