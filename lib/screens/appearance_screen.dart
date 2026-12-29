import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/haptics.dart';
import '../theme/looks.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/accent_sheet.dart';
import '../widgets/app_card.dart';
import '../widgets/card_head.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/settings_row.dart';
import '../widgets/theme_preview.dart';

/// Settings > Appearance: theme, light or dark, pure black, accent and font.
/// Everything applies at once.
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({super.key});

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  final ScrollController _scroll = ScrollController();

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('appearance-back'),
              title: 'Appearance',
              scrollController: _scroll,
            ),
            Expanded(
              child: SettingsSwitchTheme(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.screen,
                    Spacing.sm,
                    Spacing.screen,
                    Spacing.block,
                  ),
                  children: [
                    _themeCard(context, store),
                    const SizedBox(height: Spacing.md),
                    _colourCard(context, store),
                    const SizedBox(height: Spacing.md),
                    _fontCard(context, store),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const EdgeInsets _cardPadding = EdgeInsets.fromLTRB(
    0,
    Spacing.cardInset,
    0,
    Spacing.sm,
  );

  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Spacing.cardInset),
    child: child,
  );

  Widget _themeCard(BuildContext context, ExpenseStore store) {
    final black = store.look.alwaysBlack;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AppCard(
      padding: _cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _inset(const CardHead('Theme')),
          const SizedBox(height: Spacing.lg),
          _inset(_themeGrid(store)),
          const SizedBox(height: Spacing.screen),
          _inset(
            PillSegments(
              fullWidth: true,
              labels: const ['Light', 'Auto', 'Dark'],
              keys: const [
                Key('appearance-light'),
                Key('appearance-auto'),
                Key('appearance-dark'),
              ],
              selected: const [
                'light',
                'system',
                'dark',
              ].indexOf(store.themeMode),
              onChanged: (i) =>
                  store.setThemeMode(const ['light', 'system', 'dark'][i]),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          SettingsSwitchRow(
            switchKey: const Key('appearance-pure-black'),
            inset: Spacing.cardInset,
            icon: AppIcons.pureBlack,
            title: 'Pure black',
            subtitle: black && dark
                ? 'Always on in ${store.look.label}'
                : 'Dark mode only',
            value: store.pureBlack || black,
            onChanged: black ? null : store.setPureBlack,
          ),
        ],
      ),
    );
  }

  Widget _themeGrid(ExpenseStore store) {
    const columns = 4;
    final looks = AppLook.values;
    return Column(
      children: [
        for (var row = 0; row < looks.length; row += columns) ...[
          if (row > 0) const SizedBox(height: 18),
          Row(
            children: [
              for (var i = row; i < row + columns; i++) ...[
                if (i > row) const SizedBox(width: Spacing.md),
                Expanded(child: _ThemeChoice(store: store, look: looks[i])),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _colourCard(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    // With Match wallpaper on and a resolved seed, the app really uses the
    // wallpaper colour; the row shows that, not the stored accent.
    final wallpaper = store.materialYou && store.dynamicSeedArgb != null;
    final seed = store.accentSeed;
    return AppCard(
      padding: _cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _inset(const CardHead('Colour')),
          const SizedBox(height: Spacing.sm),
          SettingsRow(
            key: const Key('settings-accent'),
            inset: Spacing.cardInset,
            icon: AppIcons.palette,
            title: 'Accent colour',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: seed == null ? colors.accent : Color(seed),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 104),
                  child: Text(
                    wallpaper
                        ? 'Wallpaper'
                        : store.accentFromTheme
                        ? 'From theme'
                        : ExpenseStore.accentName(store.accent),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(color: colors.textSecondary),
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                const SettingsChevron(),
              ],
            ),
            onTap: () => showAccentSheet(context),
          ),
          if (_android)
            SettingsSwitchRow(
              switchKey: const Key('appearance-wallpaper'),
              inset: Spacing.cardInset,
              icon: AppIcons.wallpaper,
              title: 'Match wallpaper',
              value: store.materialYou,
              onChanged: store.setMaterialYou,
            ),
        ],
      ),
    );
  }

  Widget _fontCard(BuildContext context, ExpenseStore store) => AppCard(
    padding: _cardPadding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _inset(const CardHead('Font')),
        const SizedBox(height: Spacing.sm),
        for (final font in AppFont.values)
          _FontChoice(
            font: font,
            selected: store.font == font,
            onTap: () => store.setFont(font),
          ),
      ],
    ),
  );
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({required this.store, required this.look});

  final ExpenseStore store;
  final AppLook look;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selected = store.look == look;
    final seed = store.accentSeed;
    void pick() {
      if (selected) return;
      Haptics.selection();
      store.setLook(look);
    }

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: look.label,
      onTap: pick,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('appearance-theme-${look.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: pick,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ThemePreview(
                  look: look,
                  pureBlack: store.pureBlack,
                  seed: seed == null ? null : Color(seed),
                ),
                if (selected)
                  Positioned(
                    left: -4,
                    top: -4,
                    right: -4,
                    bottom: -4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          ThemePreview.radius + 4,
                        ),
                        border: Border.all(color: colors.accent, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                look.label,
                maxLines: 1,
                style: AppType.label.copyWith(
                  fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One font, written in itself.
class _FontChoice extends StatelessWidget {
  const _FontChoice({
    required this.font,
    required this.selected,
    required this.onTap,
  });

  final AppFont font;
  final bool selected;
  final VoidCallback onTap;

  static const double _sample = 23350;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final family = AppTheme.familyOf(font);
    final value = AppType.value.copyWith(
      fontFamily: family,
      fontFamilyFallback: font.fallback,
      color: colors.textPrimary,
    );
    void pick() {
      if (selected) return;
      Haptics.selection();
      onTap();
    }

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '${font.label}, ${font.note}',
      onTap: pick,
      excludeSemantics: true,
      child: InkWell(
        key: Key('appearance-font-${font.id}'),
        onTap: pick,
        borderRadius: AppShape.of(context).innerRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.cardInset,
              vertical: Spacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        font.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: value,
                      ),
                      Text(
                        font.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.label.copyWith(
                          fontFamily: family,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Text(
                  '${displaySymbol()} ${moneyNumber(_sample)}',
                  maxLines: 1,
                  style: value.copyWith(fontFeatures: AppType.tabular),
                ),
                const SizedBox(width: Spacing.md),
                SizedBox(
                  width: 24,
                  child: selected
                      ? Icon(AppIcons.check, size: 24, color: colors.accent)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
