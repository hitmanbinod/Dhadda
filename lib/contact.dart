import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'version.dart';
import 'widgets/app_snack_bar.dart';

/// Who makes Dhadda. PRIVACY.md and the privacy page name the same address.
const kDeveloperName = 'Binod Acharya';
const kDeveloperEmail = 'binod45acharya@gmail.com';

/// The mail app on a new message. `ContactBridge.kt` is the Android side.
abstract final class Contact {
  static const channel = MethodChannel('expense/contact');

  static Future<void> write(BuildContext context) =>
      _open(context, subject: 'Dhadda', body: '');

  /// A message that already says what a bug report needs. Only the app and the
  /// phone: never an entry, an amount or a name.
  static Future<void> report(BuildContext context) async {
    var phone = const <String, String>{};
    try {
      phone = await channel.invokeMapMethod<String, String>('phone') ?? phone;
    } on PlatformException {
      // The message does without it.
    } on MissingPluginException {
      // Not on a phone.
    }
    if (!context.mounted) return;
    await _open(
      context,
      subject: 'Dhadda $kAppVersion: a problem',
      body: reportBody(phone),
    );
  }

  static String reportBody(Map<String, String> phone) => [
    'What went wrong?',
    '',
    '',
    'What did you do just before?',
    '',
    '',
    '---',
    'Dhadda $kBuildStamp',
    if (phone['android'] case final String android) 'Android $android',
    ?phone['model'],
  ].join('\n');

  static Future<void> _open(
    BuildContext context, {
    required String subject,
    required String body,
  }) async {
    var opened = false;
    try {
      opened =
          await channel.invokeMethod<bool>('email', {
            'to': kDeveloperEmail,
            'subject': subject,
            'body': body,
          }) ??
          false;
    } on PlatformException {
      // As without a mail app.
    } on MissingPluginException {
      // As without a mail app.
    }
    if (opened) return;
    await Clipboard.setData(const ClipboardData(text: kDeveloperEmail));
    if (!context.mounted) return;
    AppSnackBar.show(context, 'No mail app here. Address copied.');
  }
}
