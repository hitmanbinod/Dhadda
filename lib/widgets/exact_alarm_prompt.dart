import 'package:flutter/material.dart';

import '../sync/reminders.dart';
import 'app_snack_bar.dart';

/// In-context exact-alarm explanation, shown when a reminder is saved without
/// the system "Alarms & reminders" access (not pre-granted on Android 14+).
/// The reminder is still scheduled via the inexact fallback, so nothing is
/// lost if the user declines. Loans and bills share it.
Future<void> promptExactAlarms(ScaffoldMessengerState messenger) async {
  if (await Reminders.canUseExactAlarms()) return;
  if (!messenger.mounted) return;
  AppSnackBar.showOn(
    messenger,
    'For on-time reminders, allow “Alarms & reminders” for Dhadda in system settings. Without it, reminders may arrive late.',
    actionLabel: 'Open settings',
    onAction: () => Reminders.requestExactAlarmAccess(),
    duration: const Duration(seconds: 8),
  );
}
