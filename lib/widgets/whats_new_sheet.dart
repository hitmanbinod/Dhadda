import 'package:flutter/material.dart';

import '../whats_new.dart';
import 'notice_card.dart';

/// "What's new" on the shared [NoticeCard]. [onSeeAll], when given, adds a
/// "See all changes" button that closes the card and then calls it.
Future<void> showWhatsNewSheet(
  BuildContext context, {
  required String version,
  required List<WhatsNewItem> items,
  VoidCallback? onSeeAll,
}) {
  return showNoticeCard<void>(
    context,
    builder: (context) => NoticeCard(
      title: "What's new in ${whatsNewTitleVersion(version)}",
      subtitle: 'Dhadda is up to date.',
      hero: kWhatsNewHeroes[version],
      items: items,
      actions: [
        (
          key: const Key('whats-new-done'),
          label: 'Got it',
          onTap: () => Navigator.of(context).pop(),
        ),
        if (onSeeAll != null)
          (
            key: const Key('whats-new-all'),
            label: 'See all changes',
            onTap: () {
              Navigator.of(context).pop();
              onSeeAll();
            },
          ),
      ],
    ),
  );
}
