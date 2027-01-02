import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../sync/ask_alerts.dart';
import '../sync/pay_apps.dart';
import '../sync/sms.dart';
import '../sync/sms_scan.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/pay_app_sheets.dart';
import '../widgets/settings_row.dart';
import '../widgets/sms_consent_sheet.dart';
import '../widgets/sms_senders_sheet.dart';

/// Everything that reads payments by itself: bank SMS and app notifications.
class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();

  /// Null until the phone has answered.
  bool? _smsAllowed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Either access can be given or taken away in the system settings.
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    _checkAccess();
    askAlerts.refresh();
    final allowed = await SmsReader.hasPermission();
    if (mounted) setState(() => _smsAllowed = allowed);
  }

  /// Back from giving access, and it is still off: how to unlock it. With the
  /// app lock on, that is when this page is next opened.
  Future<void> _checkAccess() async {
    await payApps.refresh();
    if (!mounted || !payApps.givingAccess) return;
    final route = ModalRoute.of(context);
    // Being closed by the app lock.
    if (route == null || !route.isActive) return;
    payApps.givingAccess = false;
    if (payApps.available &&
        !payApps.allowed &&
        payApps.lockable &&
        route.isCurrent) {
      await showAccessBlockedSheet(context);
    }
  }

  /// "Ask right away" needs notifications, and SMS or an app to hear from.
  Future<void> _setAsk(bool on) async {
    if (!on) return askAlerts.setOn(false);
    if (!await confirmAskRightAway(context) || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    var allowed = await SmsReader.hasPermission();
    if (!allowed && !payApps.reading) {
      if (!mounted) return;
      // It says itself when it is refused.
      if (!await askForSms(context)) return;
      allowed = true;
    }
    await askAlerts.permit();
    if (mounted) setState(() => _smsAllowed = allowed);
    if (!askAlerts.notify) {
      AppSnackBar.action(
        messenger,
        'Notification permission needed.',
        icon: AppIcons.reminder,
        actionLabel: 'Open settings',
        onAction: askAlerts.openSettings,
      );
    } else if (!payApps.reading && !(allowed && askAlerts.sms)) {
      showSmsPermissionNeeded(messenger);
    } else {
      await askAlerts.setOn(true);
    }
  }

  /// Auto only goes on, and stays usable, with access to the messages.
  Future<void> _useAutoSms(ExpenseStore store) async {
    final allowed = await askForSms(context, auto: true);
    if (mounted) setState(() => _smsAllowed = allowed);
    if (allowed) await store.setSmsMode('auto');
  }

  Future<void> _allowSms() async {
    final allowed = await askForSms(context);
    if (mounted) setState(() => _smsAllowed = allowed);
  }

  Future<void> _scan(ExpenseStore store) async {
    await scanSmsNow(context, store);
    // It may have just been given, or refused.
    await _check();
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
              backKey: const Key('tracking-back'),
              title: 'Automatic tracking',
              scrollController: _scroll,
            ),
            Expanded(
              child: SettingsSwitchTheme(
                child: ListenableBuilder(
                  listenable: Listenable.merge([payApps, askAlerts]),
                  builder: (context, _) => ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.screen,
                      Spacing.sm,
                      Spacing.screen,
                      Spacing.block,
                    ),
                    children: _rows(context, store),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _rows(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    final available = payApps.available;
    final on = payApps.on;
    final apps = payApps.reading;
    final blocked = _smsAllowed == false;
    final auto = store.smsMode == 'auto';
    final needsSms = blocked && (auto || apps);
    final stopped = payApps.stopped;
    final left = payApps.autostart == 'off' || payApps.autostart == 'unknown'
        ? 1
        : 0;
    final ask = askAlerts.on;
    // On, but what it needs was taken away since.
    final askBlocked =
        ask &&
        (!askAlerts.notify ||
            !apps && (!askAlerts.sms || _smsAllowed == false));
    // Without notification access there is only Autostart to show.
    final keep = on || ask && payApps.autostart != 'none';
    final names = [
      for (final a in payApps.apps)
        if (a.chosen) a.label,
    ].join(', ');
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: Spacing.lg),
        child: Text(
          available
              ? 'Dhadda finds payments in bank SMS and app notifications, '
                    'right on this phone.'
              : 'Dhadda finds payments in bank SMS, right on this phone.',
          style: AppType.caption.copyWith(color: colors.textSecondary),
        ),
      ),
      SettingsCard(
        children: [
          SettingsRow(
            key: const Key('settings-sms-scan'),
            icon: AppIcons.checklist,
            title: 'Check payments',
            titleMaxLines: 2,
            subtitle: !apps
                ? 'Bank SMS'
                : blocked
                ? 'Notifications'
                : 'SMS and notifications',
            trailing: store.smsToCheck > 0
                ? SettingsValue('${store.smsToCheck} to check')
                : const SettingsChevron(),
            onTap: () => _scan(store),
          ),
          if (askAlerts.available)
            SettingsSwitchRow(
              switchKey: const Key('tracking-ask'),
              icon: AppIcons.reminder,
              title: 'Ask right away',
              titleMaxLines: 2,
              subtitle: askBlocked
                  ? 'Needs permission'
                  : 'A notification after each payment',
              subtitleColor: askBlocked ? colors.expense : null,
              value: ask,
              onChanged: _setAsk,
            ),
          if (keep)
            SettingsRow(
              key: const Key('tracking-keep'),
              icon: AppIcons.sync,
              iconColor: stopped ? colors.expense : null,
              title: 'Keep it working',
              titleMaxLines: 2,
              subtitle: stopped
                  ? 'Stopped by your phone'
                  : 'Stop your phone from pausing it',
              subtitleColor: stopped ? colors.expense : null,
              trailing: stopped
                  ? const SettingsValue('Fix')
                  : left > 0
                  ? SettingsValue('$left left')
                  : const SettingsChevron(),
              onTap: () => showKeepWorkingSheet(context),
            ),
          SettingsRow(
            key: const Key('settings-sms-accounts'),
            icon: AppIcons.wallet,
            title: 'My accounts',
            titleMaxLines: 2,
            subtitle: 'Your own wallets and banks',
            trailing: SettingsValue(
              store.ownAccounts.isEmpty
                  ? 'None'
                  : '${store.ownAccounts.length}',
            ),
            onTap: () => showMyAccountsSheet(context),
          ),
        ],
      ),
      const SettingsSectionTitle('Bank SMS'),
      SettingsCard(
        children: [
          SettingsRow(
            icon: AppIcons.sms,
            title: 'SMS import',
            titleMaxLines: 2,
            subtitle: needsSms ? 'Needs permission' : null,
            subtitleColor: colors.expense,
            onTap: needsSms
                ? () => auto ? _useAutoSms(store) : _allowSms()
                : null,
            trailing: PillSegments(
              compact: true,
              labels: const ['Manual', 'Auto'],
              keys: const [
                Key('settings-sms-manual'),
                Key('settings-sms-auto'),
              ],
              selected: auto ? 1 : 0,
              onChanged: (i) =>
                  i == 0 ? store.setSmsMode('manual') : _useAutoSms(store),
            ),
          ),
          SettingsRow(
            key: const Key('settings-sms-senders'),
            icon: AppIcons.filter,
            title: 'Allowed senders',
            titleMaxLines: 2,
            trailing: SettingsValue(
              store.smsSenders.isEmpty
                  ? 'All banks'
                  : '${store.smsSenders.length}',
            ),
            onTap: () => showSmsSendersSheet(context),
          ),
        ],
      ),
      if (available) ...[
        const SettingsSectionTitle('App notifications'),
        SettingsCard(
          children: [
            SettingsRow(
              key: const Key('tracking-access'),
              icon: AppIcons.reminder,
              title: 'Notification access',
              titleMaxLines: 2,
              subtitle: 'For apps that don’t send SMS',
              trailing: SettingsValue(on ? 'On' : 'Off'),
              onTap: () => askForNotices(context),
            ),
            SettingsRow(
              key: const Key('tracking-apps'),
              icon: AppIcons.pay,
              title: 'Payment apps',
              titleMaxLines: 2,
              subtitle: !on
                  ? 'Turn on notification access first'
                  : names.isEmpty
                  ? null
                  : names,
              trailing: SettingsValue('${on ? payApps.chosen : 0} on'),
              onTap: () =>
                  on ? showPaymentAppsSheet(context) : askForNotices(context),
            ),
          ],
        ),
      ],
    ];
  }
}
