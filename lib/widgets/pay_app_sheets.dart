import 'package:flutter/material.dart';

import '../sync/pay_apps.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'settings_row.dart';

/// The sheets of app notifications: which apps are read, and what the phone
/// needs to keep reading them.

Future<void> showPaymentAppsSheet(BuildContext context) =>
    _show(context, const _AppsSheet(others: false));

Future<void> showKeepWorkingSheet(BuildContext context) =>
    _show(context, const _KeepSheet());

Future<void> _show(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => sheet,
    );

Widget _done(BuildContext context, String key) => FormSheetFooter(
  cta: 'Done',
  enabled: true,
  saveKey: Key(key),
  showCancel: false,
  onSave: () => Navigator.of(context).pop(),
);

/// The app's own icon in the shared tile, or its first letter.
class _AppBadge extends StatelessWidget {
  const _AppBadge(this.app);

  final PayApp app;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final icon = app.icon;
    final letter = Text(
      app.label.isEmpty ? '?' : app.label.characters.first,
      textScaler: TextScaler.noScaling,
      style: AppType.body.copyWith(
        fontWeight: FontWeight.w600,
        color: colors.accent,
      ),
    );
    return ExcludeSemantics(
      child: AppIconTile(
        style: AppIconTiles.medium,
        tint: colors.accent,
        alwaysFilled: true,
        child: icon == null
            ? letter
            : Image.memory(
                icon,
                width: 28,
                height: 28,
                cacheWidth: 96,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => letter,
              ),
      ),
    );
  }
}

/// "Payment apps", or with [others] "Add another app": a switch per app.
class _AppsSheet extends StatelessWidget {
  const _AppsSheet({required this.others});

  final bool others;

  @override
  Widget build(BuildContext context) => SettingsSwitchTheme(
    child: ListenableBuilder(
      listenable: payApps,
      builder: (context, _) {
        final apps = [
          for (final a in payApps.apps)
            if (others ? !a.known && (a.seen || a.chosen) : a.known || a.chosen)
              a,
        ];
        return FormSheetShell(
          title: others ? 'Add another app' : 'Payment apps',
          subtitle: others
              ? 'Apps that sent a notification since you gave access. Only '
                    'their names are noted.'
              : 'Dhadda reads payments only from the apps you switch on.',
          footer: _done(context, others ? 'other-apps-done' : 'pay-apps-done'),
          children: [
            if (others && apps.isEmpty)
              Text(
                'No other app has sent a notification yet.',
                style: AppType.body.copyWith(
                  color: AppColors.of(context).textSecondary,
                ),
              )
            else
              SettingsCard(
                children: [
                  for (final a in apps)
                    SettingsSwitchRow(
                      switchKey: Key('pay-app-${a.package}'),
                      leading: _AppBadge(a),
                      title: a.label,
                      titleMaxLines: 2,
                      value: a.chosen,
                      onChanged: (on) {
                        Haptics.selection();
                        payApps.choose(a.package, on);
                      },
                    ),
                  if (!others)
                    SettingsRow(
                      key: const Key('pay-apps-add'),
                      icon: AppIcons.add,
                      title: 'Add another app',
                      titleMaxLines: 2,
                      trailing: const SettingsChevron(),
                      onTap: () =>
                          _show(context, const _AppsSheet(others: true)),
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );
}

class _KeepSheet extends StatefulWidget {
  const _KeepSheet();

  @override
  State<_KeepSheet> createState() => _KeepSheetState();
}

class _KeepSheetState extends State<_KeepSheet> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    payApps.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the phone's own settings.
    if (state == AppLifecycleState.resumed) payApps.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: payApps,
    builder: (context, _) {
      final colors = AppColors.of(context);
      final done = Icon(
        AppIcons.check,
        size: 20,
        color: colors.accent,
        semanticLabel: 'Done',
      );
      final stopped = payApps.stopped;
      return FormSheetShell(
        title: 'Keep it working',
        subtitle:
            'Your phone stops apps you swipe away. Without these, payments '
            'after that are missed.',
        footer: _done(context, 'keep-done'),
        children: [
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('keep-access'),
                icon: AppIcons.reminder,
                title: 'Notification access',
                titleMaxLines: 2,
                subtitle: stopped
                    ? 'Stopped. Turn it off and on again'
                    : payApps.allowed
                    ? 'Allowed'
                    : 'Off',
                subtitleColor: stopped ? colors.expense : null,
                trailing: payApps.allowed && !stopped
                    ? done
                    : const SettingsValue('Open'),
                onTap: payApps.openAccess,
              ),
              if (payApps.autostart != 'none')
                SettingsRow(
                  key: const Key('keep-autostart'),
                  icon: AppIcons.restart,
                  title: 'Autostart',
                  subtitle: payApps.autostart == 'on'
                      ? 'On'
                      : 'Find Dhadda and turn it on',
                  trailing: payApps.autostart == 'on'
                      ? done
                      : const SettingsValue('Open'),
                  onTap: payApps.openAutostart,
                ),
            ],
          ),
        ],
      );
    },
  );
}
