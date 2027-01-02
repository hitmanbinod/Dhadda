import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/page_top_bar.dart';

/// The privacy policy. PRIVACY.md says the same; a test holds them together.
const kPrivacySections = <({String title, String body})>[
  (
    title: 'In short',
    body:
        'No account, no ads, no tracking. What you record stays on this phone '
        'unless you share it.',
  ),
  (
    title: 'SMS',
    body:
        'Read only if you allow it, on this phone, to find payments. Whole '
        'messages are never saved or sent. Dhadda keeps a code for each '
        'payment message so it isn’t added twice and can be shown from its '
        'entry. Entries made from messages are yours to edit or delete. With '
        '“Ask right away” on, Android tells Dhadda when an SMS arrives, and '
        'Dhadda reads it then, on this phone.',
  ),
  (
    title: 'Payment notifications',
    body:
        'Read only if you allow it, and only from the apps you switch on. '
        'Android then shows Dhadda every app’s notifications, but of the other '
        'apps it keeps only the name. What it reads waits on this phone until '
        'you check it, then its text is deleted, after 90 days at the latest. '
        'To let you add any app, it lists the apps on this phone while you '
        'choose, and does not keep the list. None of this is sent anywhere.',
  ),
  (
    title: 'Your computer',
    body: 'If you link one, your entries go to it over your own network.',
  ),
  (
    title: 'Camera and photos',
    body:
        'Used only when you scan a code or add a picture. Pictures stay on '
        'this phone, except in a backup you make.',
  ),
  (
    title: 'Backups',
    body:
        'Files you export are yours to keep safe. They hold your entries, '
        'receipts, QR cards and profile photo. Dhadda never uploads them. Auto '
        'backup, if you switch it on, saves to a folder you choose. Those files '
        'have no password unless you set one, and they stay when you erase all '
        'data.',
  ),
  (
    title: 'Statements',
    body:
        'A statement you import is read on this phone. Dhadda keeps the '
        'entries you add, not the file.',
  ),
  (
    title: 'Updates',
    body:
        'When you open Dhadda, it asks GitHub for a newer version, at most '
        'every 15 minutes, and again when you open About. You can switch this '
        'off there; then it asks only when you tap “Check for updates”. GitHub '
        'sees your internet address, as any website does. Your entries are '
        'never sent. A copy from an app store doesn’t ask.',
  ),
  (
    title: 'Deleting',
    body:
        'Erase all data, in Settings, removes what Dhadda keeps on this phone. '
        'Uninstalling does too.',
  ),
  (
    title: 'Questions',
    body:
        'Write to binod45acharya@gmail.com, or open an issue on Dhadda’s GitHub '
        'page: github.com/hitmanbinod/Dhadda. “Report a problem”, in About, '
        'opens your mail app with the app version, Android version and phone '
        'model filled in. You see it before you send it.',
  ),
];

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('privacy-back'),
              title: 'Privacy',
              scrollController: _scroll,
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(
                  Spacing.screen,
                  Spacing.sm,
                  Spacing.screen,
                  Spacing.block,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, section) in kPrivacySections.indexed) ...[
                      if (i > 0) const SizedBox(height: Spacing.block),
                      Semantics(
                        header: true,
                        child: Text(
                          section.title,
                          style: AppType.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        section.body,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
