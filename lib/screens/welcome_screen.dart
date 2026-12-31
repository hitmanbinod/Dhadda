import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_card.dart';
import '../widgets/backup_import.dart';
import '../widgets/balance_card.dart';
import '../widgets/currency_picker.dart';
import '../widgets/form/pinned_save_bar.dart';
import '../widgets/group_widgets.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/settings_row.dart';
import '../widgets/titled_card.dart';

/// First run only: one page, no carousel. Shown by the shell on a new install
/// (nothing recorded, no entries), after the lock screen. Start, or a restore
/// that brings entries in, ends it for good.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const _points = [
    (AppIcons.offline, 'Works offline', 'No account, no internet needed'),
    (AppIcons.lock, 'Private', 'Your data never leaves the phone'),
    (AppIcons.computer, 'On your computer too', 'Open it there with Link to PC'),
  ];

  /// Opens the file picker and runs the same import as Settings. A restore
  /// that brings entries in ends Welcome and Home is shown.
  Future<void> _restore(ExpenseStore store) async {
    final imported = await importBackupFile(context, store);
    if (imported && store.transactions.isNotEmpty) {
      await store.completeOnboarding();
    }
  }

  Future<void> _pickCurrency(ExpenseStore store) async {
    final picked = await pickCurrency(context, store);
    if (picked != null) await store.setCurrency(picked);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.page,
                MediaQuery.paddingOf(context).top + Spacing.lg,
                AppSpacing.page,
                Spacing.block,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _opening(colors),
                  const SizedBox(height: Spacing.block),
                  AppCard.rows(
                    children: [
                      for (final (icon, title, text) in _points)
                        GroupRow(
                          leading: AppIconTile(
                            style: AppIconTiles.medium,
                            tint: colors.accent,
                            alwaysFilled: true,
                            child: AppIcon(
                              icon,
                              size: AppIconSize.tile,
                              color: colors.accent,
                            ),
                          ),
                          title: title,
                          subtitle: text,
                          subtitleLines: 2,
                        ),
                    ],
                  ),
                  const SizedBox(height: Spacing.block),
                  _choices(store, colors),
                ],
              ),
            ),
          ),
          PinnedSaveBar(
            label: 'Start',
            onPressed: store.completeOnboarding,
            below: TextButton(
              key: const Key('welcome-restore'),
              onPressed: () => _restore(store),
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                minimumSize: const Size.fromHeight(Sizes.minTap),
                textStyle: AppType.body.inFont(context).copyWith(fontWeight: FontWeight.w500),
              ),
              child: const Text('Restore a backup'),
            ),
          ),
        ],
      ),
    );
  }

  /// The app's one deep card, as Home's balance will be.
  Widget _opening(AppColors colors) => HeroCard(
    padding: const EdgeInsets.all(Spacing.cardInset),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppIconTiles.medium.radius),
            child: Image.asset(
              'assets/icon/app_icon.png',
              width: 48,
              height: 48,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: Spacing.xxl),
        Semantics(
          header: true,
          child: Text(
            'Welcome to Dhadda',
            style: AppType.figure.copyWith(color: colors.heroInk),
          ),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Your spending, kept on this phone.',
          style: AppType.label.copyWith(color: colors.heroMute),
        ),
      ],
    ),
  );

  /// The two things worth asking before the first entry.
  Widget _choices(ExpenseStore store, AppColors colors) => TitledCard(
    title: 'Set up',
    bottom: Spacing.cardInset,
    children: [
      GroupRow(
        key: const Key('welcome-currency'),
        title: 'Currency',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              store.currency,
              style: AppType.value.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(width: Spacing.xs),
            const SettingsChevron(),
          ],
        ),
        onTap: () => _pickCurrency(store),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.cardInset,
          Spacing.xs,
          Spacing.cardInset,
          Spacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Calendar',
              style: AppType.value.copyWith(color: colors.textPrimary),
            ),
            Text(
              'AD, or Bikram Sambat (BS) as in Nepal',
              style: AppType.label.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.cardInset),
        child: Semantics(
          container: true,
          label: 'Calendar',
          child: SegmentedTabs(
            key: const Key('welcome-calendar'),
            labels: const ['AD', 'BS'],
            selectedIndex: store.calendarSystem == 'bs' ? 1 : 0,
            onChanged: (i) => store.setCalendarSystem(i == 0 ? 'ad' : 'bs'),
          ),
        ),
      ),
    ],
  );
}
