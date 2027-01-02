import 'package:flutter/material.dart';

import '../sync/pay_apps.dart';
import '../sync/sms.dart';
import '../sync/sms_scan.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'settings_row.dart';

/// Set while asking, so a second tap opens no second sheet.
bool _asking = false;

/// Access to the messages. Says what is read before Android asks, and only
/// Continue lets it ask. [auto] when it was switching Auto on that asked.
Future<bool> askForSms(BuildContext context, {bool auto = false}) async {
  if (_asking) return false;
  _asking = true;
  try {
    final messenger = ScaffoldMessenger.of(context);
    if (await SmsReader.hasPermission()) return true;
    if (!context.mounted) return false;
    final go = await _explain(
      context,
      _ConsentSheet(
        title: 'Read your bank SMS?',
        subtitle:
            'Dhadda can turn payment messages into entries, so you don’t have '
            'to type them.'
            '${auto ? ' With Auto on, it checks when you open Dhadda and adds '
                      'the clear ones.' : ''}',
        points: _points,
        key: 'sms-consent',
      ),
    );
    if (!go) return false;
    final allowed = await SmsReader.ensurePermission();
    if (!allowed) showSmsPermissionNeeded(messenger);
    return allowed;
  } finally {
    _asking = false;
  }
}

/// Notification access: what is read, before Android's page opens. With access
/// already given it opens that page, where it can be taken away.
Future<void> askForNotices(BuildContext context) async {
  if (_asking) return;
  _asking = true;
  try {
    if (!payApps.agreed) {
      final go = await _explain(
        context,
        const _ConsentSheet(
          title: 'Read notifications?',
          subtitle:
              'Some payment apps send no SMS. Dhadda can turn their '
              'notifications into entries instead.',
          points: _noticePoints,
          key: 'notice-consent',
        ),
      );
      if (!go) return;
      await payApps.agree();
      if (payApps.allowed) return;
    }
    await payApps.openAccess();
  } finally {
    _asking = false;
  }
}

/// "Ask right away", before it goes on.
Future<bool> confirmAskRightAway(BuildContext context) => _explain(
  context,
  const _ConsentSheet(
    title: 'Ask right away?',
    subtitle:
        'Dhadda can send a notification after each payment, so you can sort '
        'it in one tap.',
    points: _askPoints,
    key: 'ask-consent',
  ),
);

const _askPoints = [
  (
    AppIcons.reminder,
    'What it does',
    'Reads a bank SMS, or a switched-on app’s notification, as it arrives and '
        'asks what it was for. With Auto on, clear ones are added by '
        'themselves',
  ),
  (
    AppIcons.shield,
    'Stays on this phone',
    'Nothing is sent anywhere',
  ),
  (
    AppIcons.lock,
    'On a locked phone',
    'The buttons ask you to unlock. The amount shows unless your phone hides '
        'what notifications say',
  ),
  (
    AppIcons.tune,
    'Your choice',
    'Dhadda works without it. Turn it off here any time',
  ),
];

Future<bool> _explain(BuildContext context, Widget sheet) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => sheet,
    ) ??
    false;

const _noticePoints = [
  (
    AppIcons.reminder,
    'What it reads',
    'Only the apps you switch on. Android gives access to all, but Dhadda '
        'skips the rest unread',
  ),
  (
    AppIcons.shield,
    'Stays on this phone',
    'Payments wait here until you check them, then their text is deleted. '
        'Never sent anywhere',
  ),
  (
    AppIcons.checklist,
    'What it keeps',
    'The payment: amount, date, and the shop or person if named',
  ),
  (
    AppIcons.tune,
    'Your choice',
    'Dhadda works without it. Turn it off here any time',
  ),
];

const _points = [
  (
    AppIcons.sms,
    'What it reads',
    'SMS from the last 90 days, to find bank and wallet payments',
  ),
  (
    AppIcons.shield,
    'Stays on this phone',
    'Your messages are never sent anywhere or saved',
  ),
  (
    AppIcons.checklist,
    'What it keeps',
    'The payment: amount, date, shop and remark',
  ),
  (
    AppIcons.tune,
    'Your choice',
    'Dhadda works without it. Turn it off in phone settings any time',
  ),
];

class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet({
    required this.title,
    required this.subtitle,
    required this.points,
    required String key,
  }) : prefix = key;

  final String title;
  final String subtitle;
  final List<(IconData, String, String)> points;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return FormSheetShell(
      title: title,
      subtitle: subtitle,
      footer: FormSheetFooter(
        cta: 'Continue',
        enabled: true,
        saveKey: Key('$prefix-continue'),
        leftAction: (
          key: Key('$prefix-not-now'),
          label: 'Not now',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        onSave: () => Navigator.of(context).pop(true),
      ),
      children: [
        SettingsCard(
          children: [
            for (final (icon, title, text) in points)
              SettingsRow(
                icon: icon,
                title: title,
                titleMaxLines: 3,
                note: text,
              ),
          ],
        ),
      ],
    );
  }
}
