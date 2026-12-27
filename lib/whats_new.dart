import 'package:flutter/widgets.dart';

import 'theme/app_icons.dart';

/// One row of the "What's new" sheet.
class WhatsNewItem {
  final IconData icon;
  final String title;
  final String caption;

  const WhatsNewItem({
    required this.icon,
    required this.title,
    required this.caption,
  });
}

/// Release notes by version: up to three rows each. A version with no entry
/// shows nothing. Copy follows the Copy rules in docs/DESIGN_SYSTEM.md.
const Map<String, List<WhatsNewItem>> kWhatsNew = {
  '1.13.0': [
    WhatsNewItem(
      icon: AppIcons.statement,
      title: 'Import a statement',
      caption: 'From eSewa, or a CSV file from your bank.',
    ),
    WhatsNewItem(
      icon: AppIcons.sms,
      title: 'See the original SMS',
      caption: 'Open an entry to read what the bank sent.',
    ),
    WhatsNewItem(
      icon: AppIcons.insightChart,
      title: 'Tap your totals',
      caption: 'Spent, Income and Lent out open their lists.',
    ),
  ],
  '1.12.1': [
    WhatsNewItem(
      icon: AppIcons.reminder,
      title: 'Stays open',
      caption: 'No longer closes when notifications are off.',
    ),
    WhatsNewItem(
      icon: AppIcons.selectAll,
      title: 'Select several entries',
      caption: 'Hold one in History, then tap the others.',
    ),
    WhatsNewItem(
      icon: AppIcons.category,
      title: 'Change them together',
      caption: 'Category, account, event or delete, with Undo.',
    ),
  ],
  '1.12.0': [
    WhatsNewItem(
      icon: AppIcons.selectAll,
      title: 'Select several entries',
      caption: 'Hold one in History, then tap the others.',
    ),
    WhatsNewItem(
      icon: AppIcons.category,
      title: 'Change them together',
      caption: 'Category, account, event or delete, with Undo.',
    ),
    WhatsNewItem(
      icon: AppIcons.group,
      title: 'Add to a group',
      caption: 'Share and split many expenses in one go.',
    ),
  ],
  '1.11.0': [
    WhatsNewItem(
      icon: AppIcons.sms,
      title: 'Check before adding',
      caption: 'See what your bank SMS say, then add.',
    ),
    WhatsNewItem(
      icon: AppIcons.movedMoney,
      title: 'Your own money',
      caption: 'Moves between your accounts aren’t spending.',
    ),
    WhatsNewItem(
      icon: AppIcons.block,
      title: 'Fewer mistakes',
      caption: 'Failed payments and codes are left out.',
    ),
  ],
  '1.10.0': [
    WhatsNewItem(
      icon: AppIcons.monthlyPlan,
      title: 'Safe to spend',
      caption: 'What you can spend each day, on Home.',
    ),
    WhatsNewItem(
      icon: AppIcons.bill,
      title: 'Bills and goals',
      caption: 'Due dates, reminders and money put aside.',
    ),
    WhatsNewItem(
      icon: AppIcons.insightChart,
      title: 'New Insights',
      caption: 'A half ring, a calendar and a monthly review.',
    ),
  ],
  '1.9.0': [
    WhatsNewItem(
      icon: AppIcons.hidden,
      title: 'Hide amounts everywhere',
      caption: 'Turn it on from the eye beside Balance.',
    ),
    WhatsNewItem(
      icon: AppIcons.insightChart,
      title: 'Clearer Insights',
      caption: 'How you pay, recurring spends, rolling totals.',
    ),
    WhatsNewItem(
      icon: AppIcons.filter,
      title: 'Tidier History',
      caption: 'Filters in order and quieter day totals.',
    ),
  ],
  '1.8.0': [
    WhatsNewItem(
      icon: AppIcons.split,
      title: 'Split with',
      caption: 'Share a cost; each part shows in Ledger.',
    ),
    WhatsNewItem(
      icon: AppIcons.category,
      title: 'More icons and emoji',
      caption: 'Money, bills, food and travel choices.',
    ),
    WhatsNewItem(
      icon: AppIcons.share,
      title: 'Share an entry',
      caption: 'Send any entry as plain text.',
    ),
  ],
};

/// The newest version that has notes.
String get latestWhatsNewVersion =>
    kWhatsNew.keys.reduce((a, b) => versionIsBefore(a, b) ? b : a);

/// The notes for [version], or null when there are none.
List<WhatsNewItem>? whatsNewFor(String version) => kWhatsNew[version];

/// True when [seen] is an older version than [current]. An empty or
/// unreadable [seen] counts as older (never seen any notes).
bool versionIsBefore(String seen, String current) {
  List<int> parts(String v) => [
    for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0,
  ];
  if (seen.isEmpty) return true;
  final a = parts(seen);
  final b = parts(current);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}
