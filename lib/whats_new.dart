// Plain Dart on purpose: tool/update_manifest.dart reads this file to describe
// a release, so an older app can show what the new one brings.

/// One row of the "What's new" card.
class WhatsNewItem {
  final String title;
  final String caption;

  const WhatsNewItem({required this.title, required this.caption});

  Map<String, Object?> toJson() => {'title': title, 'caption': caption};

  /// Null unless both texts are there.
  static WhatsNewItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final title = json['title'];
    final caption = json['caption'];
    if (title is! String || caption is! String || title.isEmpty) return null;
    return WhatsNewItem(title: title, caption: caption);
  }
}

/// One mini phone of a release's picture, as data the app draws from.
class WhatsNewPhone {
  const WhatsNewPhone({
    required this.title,
    this.segment,
    this.safe = false,
    this.ticks,
    this.selected = 0,
    required this.rows,
  });

  final String title;

  /// The chosen Plan segment: 1 draws bill rows, 2 goal rows. Null is Home.
  final int? segment;
  final bool safe;

  /// Rows end in a tick circle, the first this many filled. Null draws none.
  final int? ticks;

  /// How many rows, from the top, are filled as selected entries.
  final int selected;
  final int rows;

  Map<String, Object?> toJson() => {
    'title': title,
    'segment': ?segment,
    if (safe) 'safe': true,
    'ticks': ?ticks,
    if (selected > 0) 'selected': selected,
    'rows': rows,
  };

  static WhatsNewPhone? fromJson(Object? json) {
    if (json is! Map) return null;
    final title = json['title'];
    final rows = json['rows'];
    if (title is! String || rows is! int) return null;
    int? number(String key) {
      final v = json[key];
      return v is int ? v.clamp(0, 8) : null;
    }

    final segment = number('segment');
    return WhatsNewPhone(
      title: title,
      segment: segment != null && segment <= 2 ? segment : null,
      safe: json['safe'] == true,
      ticks: number('ticks'),
      selected: number('selected') ?? 0,
      rows: rows.clamp(0, 8),
    );
  }
}

/// Release notes by version: up to three rows each. A version with no entry
/// shows nothing. Copy follows the Copy rules in docs/DESIGN_SYSTEM.md.
const Map<String, List<WhatsNewItem>> kWhatsNew = {
  '1.21.0': [
    WhatsNewItem(
      title: 'Hold the plus',
      caption: 'Slide to what you want to add, then let go.',
    ),
    WhatsNewItem(
      title: 'Shake to hide amounts',
      caption: 'Turn it on in Settings, Gestures.',
    ),
    WhatsNewItem(
      title: 'One calendar, AD or BS',
      caption: 'Tap the month on Home to switch.',
    ),
  ],
  '1.20.0': [
    WhatsNewItem(
      title: 'Ask right away',
      caption: 'Pick a category as you pay. Set it up in Automatic tracking.',
    ),
    WhatsNewItem(
      title: 'Groceries',
      caption: 'A new category. Bills is now Bills & Utilities.',
    ),
    WhatsNewItem(
      title: 'Better QR scanning',
      caption: 'Codes are read sooner, and the torch works.',
    ),
  ],
  '1.19.0': [
    WhatsNewItem(
      title: 'Backups hold everything',
      caption: 'Groups, QR cards and your photo come back too.',
    ),
    WhatsNewItem(
      title: 'Lock your auto backups',
      caption: 'Set a password in Settings, Backup.',
    ),
    WhatsNewItem(
      title: 'Safer saving',
      caption: 'You are told if a change could not be saved.',
    ),
  ],
  '1.18.1': [
    WhatsNewItem(
      title: 'Split a bill with anyone',
      caption: 'No group needed. Ledger, Groups, then the plus.',
    ),
    WhatsNewItem(
      title: 'Add people to a group',
      caption: 'Tap the person with a plus. Type names one after another.',
    ),
    WhatsNewItem(
      title: 'Fix a name',
      caption: 'Tap a person. It changes in every expense of the group.',
    ),
  ],
  '1.18.0': [
    WhatsNewItem(
      title: 'Payments from your apps',
      caption: 'Set it up in Automatic tracking.',
    ),
    WhatsNewItem(
      title: 'Edit lent and borrowed money',
      caption: 'Change the person, amount or date.',
    ),
    WhatsNewItem(
      title: 'Easier groups',
      caption: 'See who owes you, split a bill and settle up faster.',
    ),
  ],
  '1.17.0': [
    WhatsNewItem(
      title: 'A new look',
      caption: 'Every page redrawn. Eight themes in Appearance.',
    ),
    WhatsNewItem(
      title: 'Faster and smoother',
      caption: 'Opens sooner, and Home scrolls better.',
    ),
    WhatsNewItem(
      title: 'New QR cards',
      caption: 'Swipe through them. Tap a number to copy it.',
    ),
  ],
  '1.16.0': [
    WhatsNewItem(
      title: 'Spending calendar',
      caption: 'A dot for each day. Add it in Edit home.',
    ),
    WhatsNewItem(
      title: 'Your week at a glance',
      caption: 'What you spent, beside last week by today.',
    ),
    WhatsNewItem(
      title: 'Two months in one tap',
      caption: 'Pick any day to see its total and entries.',
    ),
  ],
  '1.15.1': [
    WhatsNewItem(
      title: 'Finds updates reliably',
      caption: 'Even when GitHub is busy.',
    ),
    WhatsNewItem(
      title: 'New cards for Home',
      caption: 'Coming up, Goals and To settle, in Edit home.',
    ),
    WhatsNewItem(
      title: 'Card stack',
      caption: 'Small cards in one place. Swipe, or hold to edit.',
    ),
  ],
  '1.15.0': [
    WhatsNewItem(
      title: 'New cards for Home',
      caption: 'Coming up, Goals and To settle, in Edit home.',
    ),
    WhatsNewItem(
      title: 'Card stack',
      caption: 'Small cards in one place. Swipe, or hold to edit.',
    ),
    WhatsNewItem(
      title: 'See where a tap leads',
      caption: 'It moves to its filter. Back returns to it.',
    ),
  ],
  '1.14.0': [
    WhatsNewItem(
      title: 'Updates in the app',
      caption: 'Get the next version without leaving Dhadda.',
    ),
    WhatsNewItem(
      title: 'Carry on while it downloads',
      caption: 'A ring at the top shows how far it is.',
    ),
    WhatsNewItem(
      title: 'Import a statement',
      caption: 'From eSewa, or a CSV file from your bank.',
    ),
  ],
  '1.13.0': [
    WhatsNewItem(
      title: 'Import a statement',
      caption: 'From eSewa, or a CSV file from your bank.',
    ),
    WhatsNewItem(
      title: 'See the original SMS',
      caption: 'Open an entry to read what the bank sent.',
    ),
    WhatsNewItem(
      title: 'Tap your totals',
      caption: 'Spent, Income and Lent out open their lists.',
    ),
  ],
  '1.12.1': [
    WhatsNewItem(
      title: 'Stays open',
      caption: 'No longer closes when notifications are off.',
    ),
    WhatsNewItem(
      title: 'Select several entries',
      caption: 'Hold one in History, then tap the others.',
    ),
    WhatsNewItem(
      title: 'Change them together',
      caption: 'Category, account, event or delete, with Undo.',
    ),
  ],
  '1.12.0': [
    WhatsNewItem(
      title: 'Select several entries',
      caption: 'Hold one in History, then tap the others.',
    ),
    WhatsNewItem(
      title: 'Change them together',
      caption: 'Category, account, event or delete, with Undo.',
    ),
    WhatsNewItem(
      title: 'Add to a group',
      caption: 'Share and split many expenses in one go.',
    ),
  ],
  '1.11.0': [
    WhatsNewItem(
      title: 'Check before adding',
      caption: 'See what your bank SMS say, then add.',
    ),
    WhatsNewItem(
      title: 'Your own money',
      caption: 'Moves between your accounts aren’t spending.',
    ),
    WhatsNewItem(
      title: 'Fewer mistakes',
      caption: 'Failed payments and codes are left out.',
    ),
  ],
  '1.10.0': [
    WhatsNewItem(
      title: 'Safe to spend',
      caption: 'What you can spend each day, on Home.',
    ),
    WhatsNewItem(
      title: 'Bills and goals',
      caption: 'Due dates, reminders and money put aside.',
    ),
    WhatsNewItem(
      title: 'New Insights',
      caption: 'A half ring, a calendar and a monthly review.',
    ),
  ],
  '1.9.0': [
    WhatsNewItem(
      title: 'Hide amounts everywhere',
      caption: 'Turn it on from the eye beside Balance.',
    ),
    WhatsNewItem(
      title: 'Clearer Insights',
      caption: 'How you pay, recurring spends, rolling totals.',
    ),
    WhatsNewItem(
      title: 'Tidier History',
      caption: 'Filters in order and quieter day totals.',
    ),
  ],
  '1.8.0': [
    WhatsNewItem(
      title: 'Split with',
      caption: 'Share a cost; each part shows in Ledger.',
    ),
    WhatsNewItem(
      title: 'More icons and emoji',
      caption: 'Money, bills, food and travel choices.',
    ),
    WhatsNewItem(
      title: 'Share an entry',
      caption: 'Send any entry as plain text.',
    ),
  ],
};

/// Each release's picture: three mini phones, left, centre, right. A version
/// with no entry shows no picture.
const Map<String, List<WhatsNewPhone>> kWhatsNewHeroes = {
  // The Gestures page, Home in BS, the Security page.
  '1.21.0': [
    WhatsNewPhone(title: 'Gestures', rows: 5),
    WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
    WhatsNewPhone(title: 'Security', rows: 5),
  ],
  // The tracking page, the question after a payment, the categories.
  '1.20.0': [
    WhatsNewPhone(title: 'Automatic tracking', rows: 5),
    WhatsNewPhone(title: 'What was this for?', rows: 5),
    WhatsNewPhone(title: 'Categories', rows: 5),
  ],
  // The Backup page, and what a backup now brings back.
  '1.19.0': [
    WhatsNewPhone(title: 'Groups', rows: 5),
    WhatsNewPhone(title: 'Backup', rows: 5),
    WhatsNewPhone(title: 'QR cards', rows: 5),
  ],
  // Groups, a bill split with people, a group's people.
  '1.18.1': [
    WhatsNewPhone(title: 'Groups', rows: 5),
    WhatsNewPhone(title: 'Split a bill', rows: 5),
    WhatsNewPhone(title: 'People', rows: 5),
  ],
  // The tracking page, the payments it found, a group.
  '1.18.0': [
    WhatsNewPhone(title: 'Automatic tracking', rows: 5),
    WhatsNewPhone(title: 'New payments', ticks: 3, rows: 5),
    WhatsNewPhone(title: 'Groups', rows: 5),
  ],
  // Themes, the new Home, QR cards.
  '1.17.0': [
    WhatsNewPhone(title: 'Appearance', rows: 5),
    WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
    WhatsNewPhone(title: 'QR cards', rows: 5),
  ],
  '1.16.0': _hero115,
  '1.15.1': _hero115,
  '1.15.0': _hero115,
  // Settings, the update's list, History while it downloads.
  '1.14.0': [
    WhatsNewPhone(title: 'Settings', rows: 5),
    WhatsNewPhone(title: 'Dhadda 1.14', ticks: 3, rows: 6),
    WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
  ],
  // Settings, a statement looked over, the entries it adds.
  '1.13.0': [
    WhatsNewPhone(title: 'Backup', rows: 5),
    WhatsNewPhone(title: 'From eSewa', ticks: 4, rows: 6),
    WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
  ],
  '1.12.1': _hero112,
  '1.12.0': _hero112,
  // The owner's accounts, the SMS review, the entries it adds.
  '1.11.0': [
    WhatsNewPhone(title: 'My accounts', rows: 3),
    WhatsNewPhone(title: 'From SMS', ticks: 3, rows: 5),
    WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
  ],
  // Plan's bills, Safe to spend on Home, Plan's goals.
  '1.10.0': [
    WhatsNewPhone(title: 'Plan', segment: 1, rows: 3),
    WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
    WhatsNewPhone(title: 'Plan', segment: 2, rows: 3),
  ],
};

/// Edit home, Home with its cards, History filtered by a tap.
const _hero115 = [
  WhatsNewPhone(title: 'Edit home', rows: 5),
  WhatsNewPhone(title: 'Poush 2083', safe: true, rows: 4),
  WhatsNewPhone(title: 'History', rows: 6),
];

/// History, several entries selected in it, the group they went to.
const _hero112 = [
  WhatsNewPhone(title: 'History', rows: 6),
  WhatsNewPhone(title: '3 selected', selected: 3, rows: 6),
  WhatsNewPhone(title: 'Flatmates', rows: 3),
];

/// "1.10.0" -> "1.10".
String whatsNewTitleVersion(String version) =>
    version.split('+').first.split('.').take(2).join('.');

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
