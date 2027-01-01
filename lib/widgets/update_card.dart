import 'package:flutter/material.dart';

import '../updates/app_update.dart';
import '../updates/update_controller.dart';
import '../updates/update_download.dart';
import '../whats_new.dart';
import 'notice_card.dart';

/// True while [showUpdateCard]'s card is up.
bool updateCardOpen = false;

/// "Software update" on the shared [NoticeCard]: what is new, the download as
/// it runs, then Install. Closing it never stops a download.
Future<void> showUpdateCard(BuildContext context) async {
  final before = appUpdates.state.value;
  if (before is UpdateNone) return;
  updateCardOpen = true;
  try {
    await showNoticeCard<void>(context, builder: (_) => const _UpdateCard());
  } finally {
    updateCardOpen = false;
  }
  // Put away, by a button, a tap outside or back, without choosing it.
  final after = appUpdates.state.value;
  if (after is UpdateAvailable || after is UpdateReady) {
    await appUpdates.later();
  }
}

/// Installs, or explains Android's one-time question first.
Future<void> installUpdate(BuildContext context) async {
  if (await appUpdates.install() || !context.mounted) return;
  await showNoticeCard<void>(
    context,
    builder: (context) => NoticeCard(
      title: 'One thing first',
      subtitle: 'Android asks this once.',
      items: const [
        WhatsNewItem(
          title: 'Turn on “Allow from this source”',
          caption: 'It lets Dhadda update itself.',
        ),
        WhatsNewItem(
          title: 'Then come back',
          caption: 'The update carries on.',
        ),
      ],
      actions: [
        (
          key: const Key('update-permission'),
          label: 'Open settings',
          onTap: () {
            Navigator.of(context).pop();
            appUpdates.askToInstall();
          },
        ),
        (
          key: const Key('update-permission-later'),
          label: 'Later',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

/// "31 MB"; a small file keeps one decimal.
String megabytes(int bytes) {
  final mb = bytes / 1000000;
  return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard();

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    NoticeAction button(String key, String label, VoidCallback onTap) =>
        (key: Key(key), label: label, onTap: onTap);

    return ValueListenableBuilder<UpdateState>(
      valueListenable: appUpdates.state,
      builder: (context, state, _) {
        // Only while it closes, after checks were turned off.
        if (state is! UpdateFound) return const SizedBox.shrink();
        final AppUpdate(:version, downloadSize: size, :notes, :hero) =
            state.update;
        // In full: "1.15" would look like the 1.15.0 already here.
        final name = 'Dhadda $version';
        void download() {
          close();
          appUpdates.download();
        }

        final (subtitle, actions) = switch (state) {
          UpdateAvailable() => (
            '$name · ${megabytes(size)}',
            [
              button('update-download', 'Download now', download),
              button('update-later', 'Later', close),
            ],
          ),
          UpdateDownloading(:final received) => (
            received >= size
                ? 'Checking the download'
                : 'Downloading · ${received ~/ 1000000} of ${megabytes(size)}',
            [
              button('update-hide', 'Hide', close),
              button('update-cancel', 'Cancel download', () {
                close();
                appUpdates.cancel();
              }),
            ],
          ),
          UpdateReady() => (
            '$name is ready to install.',
            [
              button('update-install', 'Install now', () {
                final navigator = Navigator.of(context);
                close();
                installUpdate(navigator.context);
              }),
              button('update-later', 'Later', close),
            ],
          ),
          UpdateFailed(:final problem) => (
            switch (problem) {
              UpdateProblem.offline =>
                'Couldn’t download. Check your internet.',
              UpdateProblem.space => 'Not enough space on this phone.',
              UpdateProblem.damaged =>
                'The download was damaged. Nothing was installed.',
              UpdateProblem.refused =>
                'This update can’t be installed on this phone.',
            },
            [
              button('update-download', 'Try again', download),
              button('update-later', 'Later', close),
            ],
          ),
        };
        return NoticeCard(
          title: 'Software update',
          subtitle: subtitle,
          warn: state is UpdateFailed,
          progress: state is UpdateDownloading ? state.received / size : null,
          label: notes.isEmpty ? null : 'What’s new',
          hero: notes.isEmpty ? null : hero,
          items: notes,
          actions: actions,
        );
      },
    );
  }
}
