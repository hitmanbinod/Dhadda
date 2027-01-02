import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../security.dart';
import '../store.dart';
import '../sync/pay_apps.dart';
import '../version.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_avatar_sheet.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/currency_picker.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/settings_row.dart';
import '../updates/update_controller.dart';
import '../sync/lan_host.dart';
import '../sync/link_sync.dart';
import '../sync/reminders.dart';
import '../sync/auto_backup.dart';
import 'about_screen.dart';
import 'accounts_screen.dart';
import 'appearance_screen.dart';
import 'backup_screen.dart';
import 'category_rules_screen.dart';
import 'edit_home_screen.dart';
import 'edit_insights_screen.dart';
import 'gestures_screen.dart';
import 'privacy_screen.dart';
import 'security_screen.dart';
import 'tracking_screen.dart';
import 'use_on_computer_screen.dart';
import 'widget_picker_screen.dart';

/// The rows of Settings. The page is built once, before it slides in: each row
/// that shows something live listens for that alone, and what has to be asked of
/// Android waits until the page has arrived.
class MenuScreen extends StatefulWidget {
  final LinkEngine engine;
  final LanHostController? host;

  /// Shared with the Settings header so its hairline follows the scroll.
  final ScrollController? scrollController;
  const MenuScreen({
    super.key,
    required this.engine,
    this.host,
    this.scrollController,
  });

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> with WidgetsBindingObserver {
  LanHostController get _lanHost => widget.host ?? lanHost;

  /// Changes with the vault, and after the Security page was open.
  final ValueNotifier<(PinVault, int)?> _vault = ValueNotifier(null);

  /// True once the page has slid in.
  final ValueNotifier<bool> _arrived = ValueNotifier(false);
  Animation<double>? _route;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _awaitArrival());
    PinVault.open().then((v) {
      if (mounted) _vault.value = (v, 0);
    });
  }

  /// Looked at after the first frame: in it the route is measured off screen,
  /// and says that it is already there.
  void _awaitArrival() {
    if (!mounted) return;
    final route = ModalRoute.of(context)?.animation;
    if (route == null || route.isCompleted) {
      _arrive();
    } else {
      _route = route..addStatusListener(_onRoute);
    }
  }

  void _onRoute(AnimationStatus status) {
    if (status == AnimationStatus.completed) _arrive();
  }

  void _arrive() {
    _route?.removeStatusListener(_onRoute);
    _route = null;
    if (!mounted || _arrived.value) return;
    _arrived.value = true;
    _askAndroid();
  }

  void _askAndroid() {
    if (!_android) return;
    autoBackup.check();
    payApps.refreshStopped();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _route?.removeStatusListener(_onRoute);
    _arrived.dispose();
    _vault.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // It can be given or taken away in the system settings.
    if (state == AppLifecycleState.resumed && _arrived.value) _askAndroid();
  }

  void _say(String msg) {
    if (!mounted) return;
    AppSnackBar.show(context, msg);
  }

  Future<void> _openGestures() async {
    final vault = _vault.value?.$1 ?? await PinVault.open();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => GesturesScreen(vault: vault)),
    );
  }

  Future<void> _openSecurity(PinVault vault) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SecurityScreen(vault: vault)),
    );
    if (mounted) _vault.value = (vault, (_vault.value?.$2 ?? 0) + 1);
  }

  @override
  Widget build(BuildContext context) {
    // Only what the plain rows show: an entry that is saved or synced while
    // Settings is open changes nothing here.
    context.select<ExpenseStore, Object>(
      (s) => (s.currency, s.look, s.calendarSystem, s.reviewNotify),
    );
    final store = context.read<ExpenseStore>();
    final colors = AppColors.of(context);

    final rows = [
      // ---------- profile ----------
      Consumer<ExpenseStore>(
        builder: (context, store, _) => Semantics(
          button: true,
          label: 'Edit profile',
          child: AppCard(
            key: const Key('settings-account-card'),
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            onTap: () => _accountDialog(context, store),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.lg,
                vertical: Spacing.sm,
              ),
              child: Row(
                children: [
                  ProfileAvatar.fromStore(store, size: 56),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          store.userName.isEmpty
                              ? 'Set your name'
                              : store.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.title.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Name and avatar',
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  const SettingsChevron(),
                ],
              ),
            ),
          ),
        ),
      ),

      // ---------- general ----------
      const SettingsSectionTitle('General'),
      SettingsCard(
        children: [
          SettingsRow(
            key: const Key('settings-currency'),
            icon: AppIcons.currency,
            title: 'Display currency',
            trailing: SettingsValue(store.currency),
            onTap: () => _currencyDialog(context, store),
          ),
          SettingsRow(
            key: const Key('settings-appearance'),
            icon: AppIcons.palette,
            title: 'Appearance',
            trailing: SettingsValue(store.look.label),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AppearanceScreen())),
          ),
          SettingsRow(
            icon: AppIcons.calendar,
            title: 'Calendar',
            note: store.calendarSystem == 'bs'
                ? 'Calendar data for 2084 onward is an estimate and may '
                      'be corrected in an update.'
                : null,
            trailing: PillSegments(
              compact: true,
              labels: const ['AD', 'BS'],
              keys: const [
                Key('settings-calendar-ad'),
                Key('settings-calendar-bs'),
              ],
              selected: store.calendarSystem == 'bs' ? 1 : 0,
              onChanged: (i) => store.setCalendarSystem(i == 0 ? 'ad' : 'bs'),
            ),
          ),
          SettingsRow(
            key: const Key('settings-gestures'),
            icon: AppIcons.phone,
            title: 'Gestures',
            subtitle: 'Shake, hold and quick add',
            trailing: const SettingsChevron(),
            onTap: _openGestures,
          ),
        ],
      ),

      // ---------- home ----------
      const SettingsSectionTitle('Home'),
      SettingsCard(
        children: [
          SettingsRow(
            key: const Key('settings-edit-home'),
            icon: AppIcons.customize,
            title: 'Edit home',
            trailing: const SettingsChevron(),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const EditHomeScreen())),
          ),
          SettingsRow(
            key: const Key('settings-edit-insights'),
            icon: AppIcons.insightChart,
            title: 'Edit insights',
            trailing: const SettingsChevron(),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const EditInsightsScreen()),
            ),
          ),
          if (_android)
            SettingsRow(
              key: const Key('settings-widgets'),
              icon: AppIcons.widgets,
              title: 'Widgets',
              trailing: const SettingsChevron(),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const WidgetPickerScreen()),
              ),
            ),
          if (_android)
            SettingsSwitchRow(
              switchKey: const Key('settings-review-notify'),
              icon: AppIcons.review,
              title: 'Monthly review',
              subtitle: 'Reminds you on the 1st at 9:00',
              value: store.reviewNotify,
              onChanged: (v) async {
                await store.setReviewNotify(v);
                // Asks for notification permission when turned on.
                if (v) await Reminders.refresh(store, askPermission: true);
              },
            ),
        ],
      ),

      // ---------- money ----------
      const SettingsSectionTitle('Money'),
      SettingsCard(
        children: [
          SettingsRow(
            key: const Key('settings-accounts'),
            icon: renderPaymentIcon('wallet'),
            title: 'Payment methods',
            trailing: const SettingsChevron(),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AccountsScreen())),
          ),
          SettingsRow(
            key: const Key('settings-auto-category'),
            icon: AppIcons.sparkle,
            title: 'Auto-category rules',
            trailing: const SettingsChevron(),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CategoryRulesScreen()),
            ),
          ),
        ],
      ),

      // ---------- privacy ----------
      const SettingsSectionTitle('Privacy'),
      SettingsCard(
        children: [
          ValueListenableBuilder(
            valueListenable: _vault,
            builder: (context, at, _) {
              final vault = at?.$1;
              return SettingsRow(
                key: const Key('settings-security'),
                icon: AppIcons.lock,
                title: 'Security',
                subtitle: vault == null
                    ? ''
                    : !vault.isEnabled
                    ? 'PIN lock and hidden amounts'
                    : vault.biometric
                    ? 'PIN and fingerprint are on'
                    : 'PIN lock is on',
                trailing: const SettingsChevron(),
                onTap: vault == null ? null : () => _openSecurity(vault),
              );
            },
          ),
        ],
      ),

      // ---------- data ----------
      const SettingsSectionTitle('Data'),
      SettingsCard(
        children: [
          if (_android)
            ListenableBuilder(
              listenable: payApps,
              builder: (context, _) => SettingsRow(
                key: const Key('settings-tracking'),
                icon: AppIcons.sms,
                title: 'Automatic tracking',
                titleMaxLines: 2,
                subtitle: payApps.stopped
                    ? 'Stopped by your phone'
                    : payApps.available
                    ? 'SMS and payment apps'
                    : 'Bank SMS',
                subtitleColor: payApps.stopped ? colors.expense : null,
                trailing: Selector<ExpenseStore, int>(
                  selector: (_, s) => s.smsToCheck,
                  builder: (_, toCheck, _) => toCheck > 0
                      ? SettingsValue('$toCheck to check')
                      : const SettingsChevron(),
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TrackingScreen(),
                  ),
                ),
              ),
            ),
          ListenableBuilder(
            listenable: autoBackup,
            builder: (context, _) => SettingsRow(
              key: const Key('settings-backup'),
              icon: AppIcons.autoBackup,
              title: 'Backup',
              // A backup that stopped has to be seen without opening the page.
              subtitle:
                  autoBackup.problem?.text ?? 'Export, import and receipts',
              subtitleColor: autoBackup.problem == null ? null : colors.expense,
              trailing: autoBackup.on
                  ? const SettingsValue('Auto')
                  : const SettingsChevron(),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const BackupScreen()),
              ),
            ),
          ),
          SettingsRow(
            key: const Key('settings-link-pc'),
            icon: AppIcons.computer,
            title: 'Link to PC',
            trailing: const SettingsChevron(),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => UseOnComputerScreen(host: _lanHost),
              ),
            ),
          ),
        ],
      ),

      // ---------- about ----------
      const SettingsSectionTitle('About'),
      SettingsCard(
        children: [
          const _VersionRow(),
          SettingsRow(
            key: const Key('settings-private'),
            icon: AppIcons.shield,
            title: 'Private by design',
            subtitle: 'Your data stays on this phone',
            trailing: const SettingsChevron(),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
          ),
          SettingsRow(
            key: const Key('settings-licences'),
            icon: AppIcons.licences,
            title: 'Licences',
            trailing: const SettingsChevron(),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Dhadda',
              applicationVersion: kAppVersion,
            ),
          ),
        ],
      ),

      // ---------- erase ----------
      const SizedBox(height: Spacing.xl),
      SettingsCard(
        children: [
          SettingsRow(
            key: const Key('settings-erase'),
            icon: AppIcons.deleteForever,
            destructive: true,
            title: 'Erase all data',
            trailing: const SettingsChevron(destructive: true),
            onTap: () => _erase(context, store),
          ),
        ],
      ),
    ];

    return SettingsSwitchTheme(
      child: ValueListenableBuilder(
        valueListenable: _arrived,
        builder: (context, arrived, _) => ListView(
          controller: widget.scrollController,
          padding: const EdgeInsets.fromLTRB(
            Spacing.screen,
            Spacing.sm,
            Spacing.screen,
            Spacing.block,
          ),
          // A screen ahead, so that flings don't hit a build spike at the edge;
          // none of it while the page slides in.
          scrollCacheExtent: ScrollCacheExtent.pixels(arrived ? 600 : 0),
          children: rows,
        ),
      ),
    );
  }

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// One sheet for the account name and avatar. Tapping the account card,
  /// its avatar or the pencil all land here.
  Future<void> _accountDialog(BuildContext context, ExpenseStore store) =>
      showAccountAvatarSheet(context, store);

  /// Currency picker: the same card and rows as every other menu.
  Future<void> _currencyDialog(BuildContext context, ExpenseStore store) async {
    final picked = await pickCurrency(context, store);
    if (picked == null || !context.mounted) return;
    await store.setCurrency(picked);
    _say('Currency set to $picked.');
  }

  Future<void> _erase(BuildContext context, ExpenseStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Erase everything?'),
        content: const Text('Everything on this phone will be deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Last chance'),
        content: const Text(
          'There is no undo. This also removes the app lock (PIN/biometric) '
          'and all settings. Really erase?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Erase everything'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await store.eraseAll();
    if (context.mounted) {
      AppSnackBar.show(context, 'All data erased.');
    }
  }
}

/// The version, and whether a newer one is waiting. Opens About.
class _VersionRow extends StatelessWidget {
  const _VersionRow();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<UpdateState>(
    valueListenable: appUpdates.state,
    builder: (context, state, _) => SettingsRow(
      key: const Key('settings-version'),
      icon: AppIcons.info,
      title: 'Dhadda $kAppVersion',
      subtitle: state is UpdateFound
          ? '${state.update.version} is out'
          : appUpdates.upToDate
          ? 'Up to date'
          : 'Built ${builtOn()}',
      trailing: _UpdateMark(waiting: state is! UpdateNone),
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const AboutScreen())),
    ),
  );
}

/// The end of the version row: a dot before the chevron while a newer version
/// is waiting.
class _UpdateMark extends StatelessWidget {
  const _UpdateMark({required this.waiting});

  final bool waiting;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (waiting) ...[
        Semantics(
          label: 'Update available',
          child: Container(
            key: const Key('settings-update-dot'),
            width: DesignTokens.noticeDot,
            height: DesignTokens.noticeDot,
            decoration: BoxDecoration(
              color: AppColors.of(context).accent,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: Spacing.xs),
      ],
      const SettingsChevron(),
    ],
  );
}
