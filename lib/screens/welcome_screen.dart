import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../sync/link_sync.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_icon.dart';
import '../widgets/currency_picker.dart';
import '../widgets/form/pinned_save_bar.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/settings_row.dart';
import 'sync_screen.dart';

/// First run only: one page, no carousel. Shown by the shell on a new install
/// (nothing recorded, no entries), after the lock screen. Start, or a restore
/// that brings entries in, ends it for good.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, this.engine});

  /// Handed to the restore screen so it can offer the same link codes.
  final LinkEngine? engine;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  ExpenseStore? _store;
  NavigatorState? _restoreNav;

  static const _points = [
    (AppIcons.offline, 'Works offline. No account.'),
    (AppIcons.lock, 'Your data never leaves the phone.'),
    (AppIcons.computer, 'Open it on your PC with Link to PC.'),
  ];

  @override
  void initState() {
    super.initState();
    _store = context.read<ExpenseStore>()..addListener(_onStore);
  }

  @override
  void dispose() {
    _store?.removeListener(_onStore);
    super.dispose();
  }

  /// A restore that brings entries in ends Welcome; the restore screen then
  /// closes and Home is what is left underneath.
  void _onStore() {
    final store = _store;
    final nav = _restoreNav;
    if (store == null || nav == null || store.transactions.isEmpty) return;
    _restoreNav = null;
    store.completeOnboarding();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      nav.popUntil((route) => route.isFirst);
    });
  }

  Future<void> _restore() async {
    final nav = Navigator.of(context);
    _restoreNav = nav;
    await nav.push<void>(
      MaterialPageRoute(builder: (_) => SyncScreen(engine: widget.engine)),
    );
    _restoreNav = null;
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
                MediaQuery.paddingOf(context).top + Spacing.xl,
                AppSpacing.page,
                Spacing.block,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ExcludeSemantics(
                      child: SizedBox(
                        width: AppIconTileSize.large,
                        height: AppIconTileSize.large,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppIconTiles.large.radius,
                          ),
                          child: Image.asset(
                            'assets/icon/app_icon.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.block),
                  Semantics(
                    header: true,
                    child: Text(
                      'Welcome to Dhadda',
                      textAlign: TextAlign.center,
                      style: AppType.sectionTitle.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    'Your spending, kept on this phone.',
                    textAlign: TextAlign.center,
                    style: AppType.body.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: Spacing.section),
                  for (final (icon, text) in _points)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Spacing.block),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: AppIcon(
                              icon,
                              size: AppIconSize.row,
                              color: colors.accent,
                            ),
                          ),
                          const SizedBox(width: Spacing.md),
                          Expanded(
                            child: Text(
                              text,
                              style: AppType.body.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: Spacing.xs),
                  SettingsCard(
                    children: [
                      SettingsRow(
                        key: const Key('welcome-currency'),
                        icon: AppIcons.currency,
                        title: 'Display currency',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              store.currency,
                              style: AppType.caption.copyWith(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: Spacing.xs),
                            const SettingsChevron(),
                          ],
                        ),
                        onTap: () => _pickCurrency(store),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.block),
                  Semantics(
                    container: true,
                    label: 'Calendar',
                    child: SegmentedTabs(
                      key: const Key('welcome-calendar'),
                      labels: const ['AD', 'BS'],
                      selectedIndex: store.calendarSystem == 'bs' ? 1 : 0,
                      onChanged: (i) =>
                          store.setCalendarSystem(i == 0 ? 'ad' : 'bs'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          PinnedSaveBar(
            label: 'Start',
            onPressed: store.completeOnboarding,
            below: TextButton(
              key: const Key('welcome-restore'),
              onPressed: _restore,
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                minimumSize: const Size.fromHeight(Sizes.minTap),
                textStyle: AppType.body.copyWith(fontWeight: FontWeight.w500),
              ),
              child: const Text('Restore a backup'),
            ),
          ),
        ],
      ),
    );
  }
}
