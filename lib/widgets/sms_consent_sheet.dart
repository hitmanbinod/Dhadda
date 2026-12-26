import 'package:flutter/material.dart';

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
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => _SmsConsentSheet(auto: auto),
    );
    if (go != true) return false;
    final allowed = await SmsReader.ensurePermission();
    if (!allowed) showSmsPermissionNeeded(messenger);
    return allowed;
  } finally {
    _asking = false;
  }
}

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

class _SmsConsentSheet extends StatelessWidget {
  const _SmsConsentSheet({required this.auto});

  final bool auto;

  @override
  Widget build(BuildContext context) {
    return FormSheetShell(
      title: 'Read your bank SMS?',
      subtitle:
          'Dhadda can turn payment messages into entries, so you don’t have '
          'to type them.'
          '${auto ? ' With Auto on, it checks when you open Dhadda and adds '
                    'the clear ones.' : ''}',
      footer: FormSheetFooter(
        cta: 'Continue',
        enabled: true,
        saveKey: const Key('sms-consent-continue'),
        leftAction: (
          key: const Key('sms-consent-not-now'),
          label: 'Not now',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        onSave: () => Navigator.of(context).pop(true),
      ),
      children: [
        SettingsCard(
          children: [
            for (final (icon, title, text) in _points)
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
