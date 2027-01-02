import 'dart:convert';

import 'package:flutter/material.dart';

import 'groups.dart';
import 'money_math.dart';
import 'qr_cards.dart';
import 'sync/capture_sort.dart' show CaptureRecord, decodeCaptures;
import 'theme/app_icons.dart';

export 'groups.dart';
export 'qr_cards.dart';

/// Currency shown across the app. Single-user MVP: one fixed symbol.
const kCurrencySymbol = '\u20B9';

/// Snapshot file-format version. Bump if fields change incompatibly.
const kSnapshotVersion = 2;

/// Icon + color palettes users can pick from (categories & events).
/// All const IconData so display never constructs fonts at runtime.
const kIconChoices = [
  Icons.restaurant,
  Icons.directions_bus,
  Icons.local_gas_station,
  Icons.home,
  Icons.shopping_bag,
  Icons.receipt_long,
  Icons.favorite,
  Icons.category,
  Icons.flight,
  Icons.hotel,
  Icons.coffee,
  Icons.shopping_cart,
  Icons.directions_car,
  Icons.train,
  Icons.local_hospital,
  Icons.school,
  Icons.sports_soccer,
  Icons.movie,
  Icons.music_note,
  Icons.pets,
  Icons.fitness_center,
  Icons.work,
  Icons.savings,
  Icons.celebration,
];

const kColorChoices = [
  0xFFEF6C00,
  0xFF1565C0,
  0xFF6A1B9A,
  0xFFC2185B,
  0xFF2E7D32,
  0xFF009688,
  0xFFC62828,
  0xFFFFA000,
  0xFF795548,
  0xFF3949AB,
  0xFF827717,
  0xFF607D8B,
];

class Category {
  final String id;
  final String name;
  final int icon;
  final int color;
  final double budget;

  /// expense | income. Older records default to expense on decode.
  final String type;

  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.budget = 0,
    this.type = 'expense',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'budget': budget,
        'type': type == 'income' ? 'income' : 'expense',
      };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? 'Other'}',
    icon: json['icon'] is int ? json['icon'] as int : Icons.category.codePoint,
    color: json['color'] is int ? json['color'] as int : 0xFF607D8B,
    budget: json['budget'] is num ? (json['budget'] as num).toDouble() : 0,
        type: json['type'] == 'income' ? 'income' : 'expense',
      );

  /// Display icon: the stored code point resolved across every glyph set the
  /// pickers can persist. The stored value is never rewritten.
  ///
  /// The Gift and Bonus seeds store code points that resolve to the Other
  /// shapes, so those two exact values are drawn as a gift and a trophy. The
  /// Health seed's heart is drawn as a plus; a heart picked by hand is stored
  /// as another code point and stays a heart.
  IconData get iconData {
    if (id == 'income_gift' && icon == Icons.category.codePoint) {
      return Icons.card_giftcard_outlined;
    }
    if (id == 'income_bonus' && icon == Icons.star.codePoint) {
      return Icons.emoji_events_outlined;
    }
    if (id == 'health' && icon == Icons.favorite.codePoint) return Icons.add;
    return resolveStoredIcon(icon, fallback: Icons.category_outlined);
  }

  /// The colour drawn for it. Health was seeded green until 1.19.0; that stored
  /// value is drawn crimson and never rewritten.
  int get shownColor =>
      id == 'health' && color == _oldHealthGreen ? kHealthCrimson : color;

  Color get colorValue => Color(shownColor);
}

const _oldHealthGreen = 0xFF2E7D32;

const kHealthCrimson = 0xFFDC143C;

/// What to store when [color] is picked for category [id]. Green picked for
/// Health is kept one step off the old seed, so that it stays green.
int pickedCategoryColor(String id, int color) =>
    id == 'health' && color == _oldHealthGreen ? color + 1 : color;

/// Added after v1.0: existing installs receive it via migration in load().
Category fuelDefault() => Category(
      id: 'fuel',
      name: 'Fuel',
      icon: Icons.local_gas_station.codePoint,
      color: 0xFF795548,
    );

/// The eight income categories, in the order shown by the Income tab. Icons
/// come from the existing account glyph tokens; colours from the category
/// palette. Bonus is the star glyph.
List<Category> defaultIncomeCategories() {
  int glyph(String key) =>
      accountIconDataForKey(key)?.codePoint ?? Icons.category.codePoint;
  return [
    Category(
      id: 'income_salary',
      name: 'Salary',
      icon: glyph('rupee'),
      color: kColorChoices[4],
      type: 'income',
    ),
    Category(
      id: 'income_business',
      name: 'Business',
      icon: glyph('bar_chart'),
      color: kColorChoices[1],
      type: 'income',
    ),
    Category(
      id: 'income_freelance',
      name: 'Freelance',
      icon: glyph('calculate'),
      color: kColorChoices[2],
      type: 'income',
    ),
    Category(
      id: 'income_gift',
      name: 'Gift',
      icon: glyph('card_giftcard'),
      color: kColorChoices[3],
      type: 'income',
    ),
    Category(
      id: 'income_refund',
      name: 'Refund',
      icon: glyph('payments'),
      color: kColorChoices[5],
      type: 'income',
    ),
    Category(
      id: 'income_interest',
      name: 'Interest',
      icon: glyph('trending_up'),
      color: kColorChoices[8],
      type: 'income',
    ),
    Category(
      id: 'income_bonus',
      name: 'Bonus',
      icon: Icons.star.codePoint,
      color: kColorChoices[7],
      type: 'income',
    ),
    Category(
      id: 'income_other',
      name: 'Other',
      icon: Icons.category.codePoint,
      color: kColorChoices[11],
      type: 'income',
    ),
  ];
}

List<Category> defaultCategories() => [
      Category(
          id: 'food',
          name: 'Food & Drinks',
          icon: Icons.restaurant.codePoint,
    color: 0xFFEF6C00,
  ),
      Category(
          id: 'travel',
          name: 'Travel',
          icon: Icons.directions_bus.codePoint,
    color: 0xFF1565C0,
  ),
      fuelDefault(),
      Category(
          id: 'rent',
          name: 'Rent',
          icon: Icons.home.codePoint,
    color: 0xFF6A1B9A,
  ),
      Category(
          id: 'shopping',
          name: 'Shopping',
          icon: Icons.shopping_bag.codePoint,
    color: 0xFFC2185B,
  ),
      Category(
          id: 'bills',
          name: 'Bills & Utilities',
          icon: Icons.receipt_long.codePoint,
    color: 0xFF00838F,
  ),
      Category(
          id: 'health',
          name: 'Health',
          icon: Icons.favorite.codePoint,
    color: kHealthCrimson,
  ),
      educationDefault(),
      groceriesDefault(),
      // Other stays last globally as the sync merge expects; the income set
      // sits immediately before it.
      ...defaultIncomeCategories(),
      Category(
          id: 'other',
          name: 'Other',
          icon: Icons.category.codePoint,
          color: 0xFF607D8B),
    ];

/// Added after the first release; older installs receive it once, in
/// `ExpenseStore.load`. So is [groceriesDefault].
Category educationDefault() => Category(
      id: 'education',
      name: 'Education',
      icon: Icons.school.codePoint,
      color: 0xFF3949AB,
    );

Category groceriesDefault() => Category(
      id: 'groceries',
      name: 'Groceries',
      icon: Icons.shopping_cart.codePoint,
      color: 0xFF2E7D32,
    );

/// Seeded in 1.17.0 to 1.19.0, until Groceries took its place. Kept to tell
/// one that was never touched.
Category funDefault() => Category(
      id: 'fun',
      name: 'Fun',
      icon: Icons.movie.codePoint,
      color: 0xFFFFA000,
    );

/// A user-made account. No balance lives here — it is a display/grouping
/// label for entries. Stable ids let two devices converge on the same set.
class Account {
  final String id;
  final String name;
  final String type; // cash | bank | card | wallet | other
  final int color; // 0 = use accent/default
  final int sortOrder;
  final bool archived;

  const Account({
    required this.id,
    required this.name,
    required this.type,
    this.color = 0,
    this.sortOrder = 0,
    this.archived = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'color': color,
        'sortOrder': sortOrder,
        'archived': archived,
      };

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        type: '${json['type'] ?? 'other'}',
        color: json['color'] is int ? json['color'] as int : 0,
        sortOrder: json['sortOrder'] is int ? json['sortOrder'] as int : 0,
        archived: json['archived'] == true,
      );

  Account copyWith({
    String? name,
    String? type,
    int? color,
    int? sortOrder,
    bool? archived,
  }) => Account(
        id: id,
        name: name ?? this.name,
        type: type ?? this.type,
        color: color ?? this.color,
        sortOrder: sortOrder ?? this.sortOrder,
        archived: archived ?? this.archived,
      );

  @override
  bool operator ==(Object other) =>
      other is Account &&
      other.id == id &&
      other.name == name &&
      other.type == type &&
      other.color == color &&
      other.sortOrder == sortOrder &&
      other.archived == archived;

  @override
  int get hashCode => Object.hash(id, name, type, color, sortOrder, archived);
}

/// Deterministic account ids: two devices migrating independently converge.
String accountIdForMode(String mode) => switch (mode) {
      'bank' => 'acct_bank',
      'card' => 'acct_card',
      'ewallet' => 'acct_ewallet',
      _ => 'acct_cash',
    };

String modeForAccountType(String type) => switch (type) {
      'bank' => 'bank',
      'card' => 'card',
      'wallet' => 'ewallet',
      _ => 'cash',
    };

List<Account> defaultAccounts() => const [
      Account(id: 'acct_cash', name: 'Cash', type: 'cash', sortOrder: 0),
      Account(id: 'acct_bank', name: 'Bank', type: 'bank', sortOrder: 1),
      Account(id: 'acct_card', name: 'Card', type: 'card', sortOrder: 2),
      Account(
        id: 'acct_ewallet',
        name: 'E-wallet',
        type: 'wallet',
        sortOrder: 3,
      ),
    ];

// ---------- ledgers ("Accounts" in the UI) ----------

/// Deterministic ids for the two built-in ledgers. Stable ids make an
/// independent migration on two devices converge without duplicate books.
const kPersonalLedgerId = 'ledger_personal';
const kBusinessLedgerId = 'ledger_business';

// --- account glyph fields (ACCOUNT = whose ledger, not how it was paid) ----
const kAccountIconTypeIcon = 'icon';
const kAccountIconTypeEmoji = 'emoji';

const kAccountIconPersonal = 'personal';
const kAccountIconBusiness = 'business';
const kAccountIconAll = 'all'; // All Accounts selection only, never a ledger.

/// The 50 account icons, in five 10-tile pages of Add account. Keys are
/// stable strings (never code points) so stored choices survive a Flutter
/// upgrade. Page 4 carries the reserved defaults so a changed built-in icon
/// can always be restored.
const kAccountIconPages = <List<MapEntry<String, IconData>>>[
  [
    MapEntry('wallet', Icons.account_balance_wallet_outlined),
    MapEntry('card', Icons.credit_card),
    MapEntry('toll', Icons.toll_outlined),
    MapEntry('receipt', Icons.receipt_long_outlined),
    MapEntry('rupee', Icons.currency_rupee),
    MapEntry('bar_chart', Icons.bar_chart),
    MapEntry('trending_up', Icons.trending_up),
    MapEntry('payments', Icons.payments_outlined),
    MapEntry('percent', Icons.percent),
    MapEntry('calculate', Icons.calculate_outlined),
  ],
  [
    MapEntry('cart', Icons.shopping_cart_outlined),
    MapEntry('coffee', Icons.coffee_outlined),
    MapEntry('restaurant', Icons.restaurant_outlined),
    MapEntry('car', Icons.directions_car_outlined),
    MapEntry('flight', Icons.flight_outlined),
    MapEntry('school', Icons.school_outlined),
    MapEntry('gift', Icons.card_giftcard_outlined),
    MapEntry('ticket', Icons.confirmation_number_outlined),
    MapEntry('bolt', Icons.bolt_outlined),
    MapEntry('monitor_heart', Icons.monitor_heart_outlined),
  ],
  [
    MapEntry('phone', Icons.phone_android_outlined),
    MapEntry('wifi', Icons.wifi),
    MapEntry('shield', Icons.shield_outlined),
    MapEntry('book', Icons.menu_book_outlined),
    MapEntry('bus', Icons.directions_bus_outlined),
    MapEntry('build', Icons.build_outlined),
    MapEntry('key', Icons.key_outlined),
    MapEntry('music', Icons.music_note_outlined),
    MapEntry('fitness', Icons.fitness_center_outlined),
    MapEntry('beach', Icons.beach_access_outlined),
  ],
  [
    MapEntry(kAccountIconAll, Icons.layers_outlined),
    MapEntry(kAccountIconPersonal, Icons.person_outline_rounded),
    MapEntry(kAccountIconBusiness, Icons.work_outline_rounded),
    MapEntry('home', Icons.home_outlined),
    MapEntry('favorite', Icons.favorite_border),
    MapEntry('star', Icons.star_border),
    MapEntry('track_changes', Icons.track_changes),
    MapEntry('schedule', Icons.schedule),
    MapEntry('eco', Icons.eco_outlined),
    MapEntry('auto_awesome', Icons.auto_awesome_outlined),
  ],
  [
    MapEntry('bank', Icons.account_balance_outlined),
    MapEntry('savings', Icons.savings_outlined),
    MapEntry('shop', Icons.storefront_outlined),
    MapEntry('family', Icons.family_restroom_outlined),
    MapEntry('office', Icons.business_center_outlined),
    MapEntry('property', Icons.real_estate_agent_outlined),
    MapEntry('exchange', Icons.currency_exchange_outlined),
    MapEntry('farm', Icons.agriculture_outlined),
    MapEntry('shares', Icons.show_chart_outlined),
    MapEntry('lending', Icons.handshake_outlined),
  ],
];

/// Flat view of [kAccountIconPages] for lookups and persistence.
final kAccountIconChoices = List<MapEntry<String, IconData>>.unmodifiable([
  ...kAccountIconPages[0],
  ...kAccountIconPages[1],
  ...kAccountIconPages[2],
  ...kAccountIconPages[3],
  ...kAccountIconPages[4],
]);

/// Glyphs a seed category is drawn with in place of its stored one. They are
/// in no picker set, so the edit sheet needs them resolvable.
const _kSeedGlyphs = <IconData>[
  Icons.emoji_events_outlined,
  Icons.attach_money,
  Icons.euro,
  Icons.currency_pound,
  Icons.currency_yen,
];

/// Resolves a stored Material icon code point against every glyph set the app
/// can persist: the original category/event set, the named account set, the
/// eight-page picker and the legacy upgrade targets. [fallback] is returned for
/// zero or unknown code points. Pure: the stored code point is never changed.
IconData resolveStoredIcon(int codePoint, {required IconData fallback}) {
  if (codePoint <= 0) return fallback;
  for (final icon in kIconChoices) {
    if (icon.codePoint == codePoint) return icon;
  }
  for (final choice in kAccountIconChoices) {
    if (choice.value.codePoint == codePoint) return choice.value;
  }
  for (final page in kCategoryIconPages) {
    for (final icon in page) {
      if (icon.codePoint == codePoint) return icon;
    }
  }
  for (final icon in _kSeedGlyphs) {
    if (icon.codePoint == codePoint) return icon;
  }
  return legacyUpgradeTargetFor(codePoint) ?? fallback;
}

/// The bill picker's icon keys, in picker order. Keys shared with the account
/// set draw that set's glyph; the rest are in [_kBillOnlyIcons].
const kBillIconKeys = [
  'bolt', 'water', 'wifi', 'phone', 'tv', 'home', //
  'gas', 'waste', 'shield', 'school', 'bank', 'movie',
  'music', 'fitness', 'medical', 'car', 'build',
];

const _kBillOnlyIcons = <String, IconData>{
  'water': Icons.water_drop_outlined,
  'tv': Icons.tv_outlined,
  'gas': Icons.local_fire_department_outlined,
  'waste': Icons.delete_outline,
  'movie': Icons.movie_outlined,
  'medical': Icons.medical_services_outlined,
};

IconData? accountIconDataForKey(String key) {
  if (_kBillOnlyIcons[key] case final icon?) return icon;
  if (key == kAccountIconPersonal) return Icons.person_outline_rounded;
  if (key == kAccountIconBusiness) return Icons.work_outline_rounded;
  if (key == kAccountIconAll) return Icons.layers_outlined;
  for (final choice in kAccountIconChoices) {
    if (choice.key == key) return choice.value;
  }
  // Legacy code points are preserved verbatim on migration, so an icon that
  // predates the named set never silently changes or disappears.
  if (key.startsWith('code:')) {
    final raw = key.substring(5);
    final code = int.tryParse(raw);
    if (code != null && code > 0) {
      for (final choice in kIconChoices) {
        if (choice.codePoint == code) return choice;
      }
      // A hand-edited/foreign code point has no safe mapping; the stored
      // value is untouched and a quiet wallet glyph is rendered instead.
      return Icons.account_balance_wallet_outlined;
    }
  }
  return null;
}

/// Most-recently-used icons first, then the curated order with no duplicates.
List<String> orderedAccountIconKeys(List<String> recent) {
  final all = kAccountIconChoices.map((e) => e.key).toList();
  final seen = <String>{};
  return [
    for (final key in recent)
      if (all.contains(key) && seen.add(key)) key,
    for (final key in all)
      if (seen.add(key)) key,
  ];
}

/// Legacy code point for an icon key; 0 for emoji accounts.
int accountIconCodePoint(String key) =>
    accountIconDataForKey(key)?.codePoint ?? 0;

/// Deterministic default for a built-in book; custom books start with wallet.
String defaultAccountIconValue(String id) => switch (id) {
      kPersonalLedgerId => kAccountIconPersonal,
      kBusinessLedgerId => kAccountIconBusiness,
      _ => 'wallet',
    };

/// Maps a legacy category-style icon code point to the new named key when
/// possible. Unlisted legacy icons are kept as `code:<n>` instead of lost.
String accountIconKeyForCodePoint(int code) {
  if (code <= 0) return defaultAccountIconValue(kPersonalLedgerId);
  // Built-ins win over the grid: the old trending-up code point is also a
  // regular choice, but a legacy Business book must keep its reserved icon.
  if (code == Icons.work.codePoint ||
      code == Icons.work_outline.codePoint ||
      code == Icons.work_outline_rounded.codePoint ||
      code == Icons.trending_up.codePoint) {
    return kAccountIconBusiness;
  }
  if (code == Icons.account_circle.codePoint ||
      code == Icons.account_circle_outlined.codePoint ||
      code == Icons.person_outline.codePoint ||
      code == Icons.person.codePoint) {
    return kAccountIconPersonal;
  }
  for (final choice in kAccountIconChoices) {
    if (choice.value.codePoint == code) return choice.key;
  }
  if (code == Icons.account_balance.codePoint ||
      code == Icons.account_balance_wallet.codePoint) {
    return 'wallet';
  }
  return 'code:$code';
}

/// Whose books an entry belongs to. Deliberately separate from [Account],
/// which is the legacy payment-method record (Cash/Bank/Card/E-wallet).
/// [createdAt] is epoch milliseconds; 0 for the deterministic seeds.
class Ledger {
  final String id;
  final String name;
  final bool isDefault;
  final int sortOrder;
  final int createdAt;

  /// Legacy icon code point, kept for older backups and sync peers.
  final int icon;

  /// `icon` or `emoji`. Older records default to `icon`.
  final String iconType;

  /// Named icon key (see [kAccountIconChoices]) or a single emoji.
  final String iconValue;

  /// Monthly budgets for this book, keyed by category id.
  final Map<String, double> budgets;

  /// What this book may spend in a month; 0 = no limit. Always written to
  /// JSON, so a record without the key comes from a peer that has no limits.
  final double monthlyLimit;

  const Ledger({
    required this.id,
    required this.name,
    this.isDefault = false,
    this.sortOrder = 0,
    this.createdAt = 0,
    this.icon = 0,
    this.iconType = kAccountIconTypeIcon,
    this.iconValue = '',
    this.budgets = const {},
    this.monthlyLimit = 0,
  });

  /// Migrated icon value, never empty for a well-formed ledger.
  String get effectiveIconValue =>
      iconValue.trim().isEmpty ? defaultAccountIconValue(id) : iconValue.trim();

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isDefault': isDefault,
        'sortOrder': sortOrder,
        'createdAt': createdAt,
        'icon': icon,
        'iconType': iconType == kAccountIconTypeEmoji
            ? kAccountIconTypeEmoji
            : kAccountIconTypeIcon,
        'iconValue': effectiveIconValue,
        'budgets': budgets,
        'monthlyLimit': monthlyLimit,
      };

  factory Ledger.fromJson(Map<String, dynamic> json) {
    final raw = json['budgets'];
    final limit = json['monthlyLimit'];
    final budgets = <String, double>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final value = entry.value;
        if (value is num) budgets['${entry.key}'] = value.toDouble();
      }
    }
    return Ledger(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      isDefault: json['isDefault'] == true,
      sortOrder: json['sortOrder'] is int ? json['sortOrder'] as int : 0,
      createdAt: json['createdAt'] is int ? json['createdAt'] as int : 0,
      icon: json['icon'] is int ? json['icon'] as int : 0,
      iconType: json['iconType'] == kAccountIconTypeEmoji
          ? kAccountIconTypeEmoji
          : kAccountIconTypeIcon,
      iconValue: '${json['iconValue'] ?? ''}',
      budgets: budgets,
      monthlyLimit: limit is num && limit.isFinite && limit > 0
          ? limit.toDouble()
          : 0,
    );
  }

  Ledger copyWith({
    String? name,
    bool? isDefault,
    int? sortOrder,
    int? createdAt,
    int? icon,
    String? iconType,
    String? iconValue,
    Map<String, double>? budgets,
    double? monthlyLimit,
  }) => Ledger(
        id: id,
        name: name ?? this.name,
        isDefault: isDefault ?? this.isDefault,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt ?? this.createdAt,
        icon: icon ?? this.icon,
        iconType: iconType ?? this.iconType,
        iconValue: iconValue ?? this.iconValue,
        budgets: budgets ?? this.budgets,
        monthlyLimit: monthlyLimit ?? this.monthlyLimit,
      );

  /// Legacy Material icon for code that still needs an [IconData]. The shared
  /// account widget renders [iconType]/[iconValue] directly instead.
  IconData get iconData {
    final fallback = id == kBusinessLedgerId
        ? Icons.work_outline_rounded
        : Icons.person_outline_rounded;
    final value = effectiveIconValue;
    if (value.startsWith('code:')) {
      final code = int.tryParse(value.substring(5));
      if (code != null) return resolveStoredIcon(code, fallback: fallback);
    }
    final resolved = accountIconDataForKey(value);
    if (resolved != null) return resolved;
    return resolveStoredIcon(icon, fallback: fallback);
  }

  @override
  bool operator ==(Object other) =>
      other is Ledger &&
      other.id == id &&
      other.name == name &&
      other.isDefault == isDefault &&
      other.sortOrder == sortOrder &&
      other.createdAt == createdAt &&
      other.icon == icon &&
      other.iconType == iconType &&
      other.effectiveIconValue == effectiveIconValue &&
      other.monthlyLimit == monthlyLimit &&
      _sameBudgets(other.budgets, budgets);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        isDefault,
        sortOrder,
        createdAt,
        icon,
        iconType,
        effectiveIconValue,
        monthlyLimit,
    Object.hashAllUnordered(
      budgets.entries.map((e) => Object.hash(e.key, e.value)),
    ),
      );
}

bool _sameBudgets(Map<String, double> a, Map<String, double> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || b[entry.key] != entry.value) return false;
  }
  return true;
}

/// Personal is the default ledger; Business is the second built-in book.
/// Both are protected from deletion (there is no delete API for ledgers).
List<Ledger> defaultLedgers() => [
      Ledger(
        id: kPersonalLedgerId,
        name: 'Personal',
        isDefault: true,
        sortOrder: 0,
        icon: Icons.person_outline_rounded.codePoint,
        iconValue: kAccountIconPersonal,
      ),
      Ledger(
        id: kBusinessLedgerId,
        name: 'Business',
        sortOrder: 1,
        icon: Icons.work_outline_rounded.codePoint,
        iconValue: kAccountIconBusiness,
      ),
    ];

bool isBuiltInLedgerId(String id) =>
    id == kPersonalLedgerId || id == kBusinessLedgerId;

/// Fills the named icon fields of a ledger written before they existed.
/// Existing choices (including emoji) are never overwritten; a legacy code
/// point is translated to a key instead of being discarded.
Ledger migrateLedgerIcon(Ledger ledger) {
  final value = ledger.iconValue.trim();
  if (value.isNotEmpty) return ledger;
  return ledger.copyWith(
    iconType: kAccountIconTypeIcon,
    iconValue: ledger.icon == 0
        ? defaultAccountIconValue(ledger.id)
        : accountIconKeyForCodePoint(ledger.icon),
  );
}

/// Which books the UI is showing.
///
/// [ledgerId] is `null` only for the combined "All accounts" view. Individual
/// selections hold a real [Ledger.id] — there is no synthetic ledger and no
/// magic id for "all", so existing transaction/loan associations stay exact.
class AccountSelection {
  const AccountSelection._(this.ledgerId);

  /// Personal, Business and every custom book combined, without duplicating
  /// any record.
  static const all = AccountSelection._(null);

  factory AccountSelection.ledger(String id) => AccountSelection._(id);

  /// Null exactly when the combined view is active.
  final String? ledgerId;

  bool get isAll => ledgerId == null;

  @override
  bool operator ==(Object other) =>
      other is AccountSelection && other.ledgerId == ledgerId;

  @override
  int get hashCode => Object.hash(runtimeType, ledgerId);
}

/// Missing/blank ledger ids (old entries, old backups, hand-edited files)
/// always land in Personal. Never throws on malformed payloads.
String ledgerIdFromJson(Object? v) {
  final id = v == null ? '' : '$v';
  return id.isEmpty ? kPersonalLedgerId : id;
}

/// Repairs a loaded ledger list: drops blank/duplicate ids, guarantees both
/// built-ins exist (with their fixed flags/order) and puts Personal first.
List<Ledger> normalizeLedgers(Iterable<Ledger> source) {
  final out = <Ledger>[];
  final seen = <String>{};
  for (final l in source) {
    if (l.id.isEmpty || !seen.add(l.id)) continue;
    out.add(migrateLedgerIcon(l));
  }
  for (final builtIn in defaultLedgers()) {
    final i = out.indexWhere((l) => l.id == builtIn.id);
    if (i < 0) {
      out.add(builtIn);
    } else {
      // Keep a renamed built-in's name, but restore its invariant flags.
      final current = migrateLedgerIcon(out[i]);
      out[i] = Ledger(
        id: builtIn.id,
        name: current.name,
        isDefault: builtIn.isDefault,
        sortOrder: builtIn.sortOrder,
        createdAt: current.createdAt,
        icon: current.icon,
        iconType: current.iconType,
        iconValue: current.iconValue.isEmpty
            ? builtIn.iconValue
            : current.iconValue,
        budgets: current.budgets,
        monthlyLimit: current.monthlyLimit,
      );
    }
  }
  out.sort((a, b) {
    final s = a.sortOrder.compareTo(b.sortOrder);
    return s != 0 ? s : a.id.compareTo(b.id);
  });
  return out;
}

class Txn {
  final String id;
  final String type; // 'expense' | 'income'
  final double amount;
  final String categoryId;
  final int date; // epoch millis
  final String note;
  final String mode; // cash | bank | card | ewallet (kept for old paths)
  final String accountId; // '' = derive from mode (old data)
  final String projectId; // '' = none
  final String ledgerId; // whose books this entry belongs to
  /// Optional merchant on an expense. Trimmed display name; null when absent.
  final String? merchant;

  /// The bill this entry paid, and the AD 'yyyy-mm-dd' due date it paid.
  /// Null for ordinary entries. Old data and peers without them read null.
  final String? billId;
  final String? billDue;

  const Txn({
    required this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.date,
    this.note = '',
    this.mode = 'cash',
    this.accountId = '',
    this.projectId = '',
    this.ledgerId = kPersonalLedgerId,
    this.merchant,
    this.billId,
    this.billDue,
  });

  /// The account to use for display/grouping, with a deterministic fallback
  /// for legacy entries that predate accounts.
  String get effectiveAccountId =>
      accountId.isEmpty ? accountIdForMode(mode) : accountId;

  bool get isExpense => type == 'expense';
  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(date);

  Txn copyWith({
    String? categoryId,
    String? projectId,
    String? ledgerId,
    String? merchant,
  }) => Txn(
        id: id,
        type: type,
        amount: amount,
        categoryId: categoryId ?? this.categoryId,
        date: date,
        note: note,
        mode: mode,
        accountId: accountId,
        projectId: projectId ?? this.projectId,
        ledgerId: ledgerId ?? this.ledgerId,
        merchant: merchant ?? this.merchant,
        billId: billId,
        billDue: billDue,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'amount': amount,
        'categoryId': categoryId,
        'date': date,
        'note': note,
        'mode': mode,
        'accountId': accountId,
        'projectId': projectId,
        'ledgerId': ledgerId,
        if (merchant != null && merchant!.isNotEmpty) 'merchant': merchant,
        if (billId != null && billId!.isNotEmpty) 'billId': billId,
        if (billDue != null && billDue!.isNotEmpty) 'billDue': billDue,
      };

  factory Txn.fromJson(Map<String, dynamic> json) => Txn(
        id: '${json['id'] ?? ''}',
        type: json['type'] == 'income' ? 'income' : 'expense',
    amount: json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
        categoryId: '${json['categoryId'] ?? 'other'}',
        date: json['date'] is int
            ? json['date'] as int
            : DateTime.now().millisecondsSinceEpoch,
        note: '${json['note'] ?? ''}',
        mode: '${json['mode'] ?? 'cash'}',
        accountId: '${json['accountId'] ?? ''}',
        projectId: '${json['projectId'] ?? ''}',
        ledgerId: ledgerIdFromJson(json['ledgerId']),
        merchant: normalizedMerchant(json['merchant']),
        billId: optionalId(json['billId']),
        billDue: optionalId(json['billDue']),
      );
}

/// A non-empty string, else null.
String? optionalId(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

const kBillRepeats = ['month', 'quarter', 'year', 'week', 'once'];
const kBillRemindDays = [-1, 0, 1, 3, 7];
const kBillDefaultRemindMinute = 540;
const kBillMaxSkips = 12;

/// Skipped due dates, oldest first, newest [kBillMaxSkips] kept.
List<String> normalizedSkips(Iterable<Object?> raw) {
  final out = {
    for (final v in raw)
      if (v is String && v.isNotEmpty) v,
  }.toList()
    ..sort();
  return out.length > kBillMaxSkips
      ? out.sublist(out.length - kBillMaxSkips)
      : out;
}

/// The largest "every N weeks / months".
const kBillMaxEvery = 99;

/// A real 'yyyy-mm-dd' Gregorian date, else null.
String? optionalIsoDate(Object? value) {
  if (value is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (m == null) return null;
  final month = int.parse(m[2]!), day = int.parse(m[3]!);
  final date = DateTime(int.parse(m[1]!), month, day);
  return date.month == month && date.day == day ? value : null;
}

/// Marks a [Bill.copyWith] / [Goal.copyWith] argument that was not passed, so
/// that null can mean "clear it".
const Object _unchanged = Object();

/// A repeating (or one-off) payment the owner expects. Paid state is derived
/// from entries carrying [Txn.billId]; nothing here records it.
class Bill {
  final String id;

  /// Whose books (Account). Never confused with [accountId] (Payment).
  final String ledgerId;
  final String name;
  final double amount;
  final String categoryId;

  /// How it is paid (Payment): legacy mode plus the payment method id.
  final String mode;
  final String accountId;

  /// month | quarter | year | week | once
  final String repeat;

  /// 'ad' | 'bs': the calendar [anchor] is written in.
  final String cal;

  /// 'yyyy-mm-dd' of the first due date, in calendar [cal].
  final String anchor;

  /// Days before the due date to remind; -1 = off.
  final int remindDays;

  /// Minute of the day for the reminder.
  final int remindMinute;
  final bool active;
  final int createdAt;

  /// AD 'yyyy-mm-dd' due dates the owner skipped.
  final List<String> skips;

  final String note;

  /// With [repeat] `week` or `month`: every N of them.
  final int every;

  /// AD 'yyyy-mm-dd': nothing is due after this day. Null = no end date.
  final String? endDate;

  /// Ends after this many cycles, skipped ones included. Null = no limit.
  final int? endCount;

  /// The bill's own picture: `icon` or `emoji`, as [Goal.iconType]. '' with an
  /// empty [iconValue] means its category's icon.
  final String iconType;

  /// Named icon key (see [kBillIconKeys]) or a single emoji; never a code
  /// point.
  final String iconValue;

  const Bill({
    required this.id,
    this.ledgerId = kPersonalLedgerId,
    required this.name,
    required this.amount,
    required this.categoryId,
    this.mode = 'cash',
    this.accountId = '',
    this.repeat = 'month',
    this.cal = 'ad',
    required this.anchor,
    this.remindDays = 1,
    this.remindMinute = kBillDefaultRemindMinute,
    this.active = true,
    this.createdAt = 0,
    this.skips = const [],
    this.note = '',
    this.every = 1,
    this.endDate,
    this.endCount,
    this.iconType = '',
    this.iconValue = '',
  });

  String get effectiveAccountId =>
      accountId.isEmpty ? accountIdForMode(mode) : accountId;

  /// [endDate] and [endCount] are cleared by passing null.
  Bill copyWith({
    String? ledgerId,
    String? name,
    double? amount,
    String? categoryId,
    String? mode,
    String? accountId,
    String? repeat,
    String? cal,
    String? anchor,
    int? remindDays,
    int? remindMinute,
    bool? active,
    int? createdAt,
    List<String>? skips,
    String? note,
    int? every,
    Object? endDate = _unchanged,
    Object? endCount = _unchanged,
    String? iconType,
    String? iconValue,
  }) => Bill(
        id: id,
        ledgerId: ledgerId ?? this.ledgerId,
        name: name ?? this.name,
        amount: amount ?? this.amount,
        categoryId: categoryId ?? this.categoryId,
        mode: mode ?? this.mode,
        accountId: accountId ?? this.accountId,
        repeat: repeat ?? this.repeat,
        cal: cal ?? this.cal,
        anchor: anchor ?? this.anchor,
        remindDays: remindDays ?? this.remindDays,
        remindMinute: remindMinute ?? this.remindMinute,
        active: active ?? this.active,
        createdAt: createdAt ?? this.createdAt,
        skips: skips ?? this.skips,
        note: note ?? this.note,
        every: every ?? this.every,
        endDate: identical(endDate, _unchanged)
            ? this.endDate
            : endDate as String?,
        endCount: identical(endCount, _unchanged)
            ? this.endCount
            : endCount as int?,
        iconType: iconType ?? this.iconType,
        iconValue: iconValue ?? this.iconValue,
      );

  /// Every key is always written: a record without one comes from a peer
  /// that does not know it, and sync keeps this device's value.
  Map<String, dynamic> toJson() => {
        'id': id,
        'ledgerId': ledgerId,
        'name': name,
        'amount': amount,
        'categoryId': categoryId,
        'mode': mode,
        'accountId': accountId,
        'repeat': repeat,
        'cal': cal,
        'anchor': anchor,
        'remindDays': remindDays,
        'remindMinute': remindMinute,
        'active': active,
        'createdAt': createdAt,
        'skips': skips,
        'note': note,
        'every': every,
        'endDate': endDate,
        'endCount': endCount,
        'iconType': iconType,
        'iconValue': iconValue,
      };

  factory Bill.fromJson(Map<String, dynamic> json) {
    final repeat = '${json['repeat'] ?? ''}';
    final days = json['remindDays'];
    final minute = json['remindMinute'];
    final skips = json['skips'];
    final every = json['every'];
    final endCount = json['endCount'];
    return Bill(
      id: '${json['id'] ?? ''}',
      ledgerId: ledgerIdFromJson(json['ledgerId']),
      name: '${json['name'] ?? ''}',
      amount: json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
      categoryId: '${json['categoryId'] ?? 'other'}',
      mode: '${json['mode'] ?? 'cash'}',
      accountId: '${json['accountId'] ?? ''}',
      repeat: kBillRepeats.contains(repeat) ? repeat : 'month',
      cal: json['cal'] == 'bs' ? 'bs' : 'ad',
      anchor: '${json['anchor'] ?? ''}',
      remindDays: days is int && kBillRemindDays.contains(days) ? days : 1,
      remindMinute: minute is int && minute >= 0 && minute < 1440
          ? minute
          : kBillDefaultRemindMinute,
      active: json['active'] != false,
      createdAt: json['createdAt'] is int ? json['createdAt'] as int : 0,
      skips: skips is List ? normalizedSkips(skips) : const [],
      note: '${json['note'] ?? ''}',
      every: every is int ? every.clamp(1, kBillMaxEvery) : 1,
      endDate: optionalIsoDate(json['endDate']),
      endCount: endCount is int && endCount > 0 ? endCount : null,
      iconType: switch (json['iconType']) {
        kAccountIconTypeEmoji => kAccountIconTypeEmoji,
        kAccountIconTypeIcon => kAccountIconTypeIcon,
        _ => '',
      },
      iconValue: '${json['iconValue'] ?? ''}',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Bill &&
      other.id == id &&
      other.ledgerId == ledgerId &&
      other.name == name &&
      other.amount == amount &&
      other.categoryId == categoryId &&
      other.mode == mode &&
      other.accountId == accountId &&
      other.repeat == repeat &&
      other.cal == cal &&
      other.anchor == anchor &&
      other.remindDays == remindDays &&
      other.remindMinute == remindMinute &&
      other.active == active &&
      other.createdAt == createdAt &&
      other.skips.join(',') == skips.join(',') &&
      other.note == note &&
      other.every == every &&
      other.endDate == endDate &&
      other.endCount == endCount &&
      other.iconType == iconType &&
      other.iconValue == iconValue;

  @override
  int get hashCode => Object.hashAll([
        id,
        ledgerId,
        name,
        amount,
        categoryId,
        mode,
        accountId,
        repeat,
        cal,
        anchor,
        remindDays,
        remindMinute,
        active,
        createdAt,
        skips.join(','),
        note,
        every,
        endDate,
        endCount,
        iconType,
        iconValue,
      ]);
}

/// Money set aside toward something. Its moves are never expenses or income.
class Goal {
  final String id;

  /// Whose books (Account).
  final String ledgerId;
  final String name;

  /// `icon` or `emoji`, as ledgers.
  final String iconType;

  /// Named icon key or a single emoji.
  final String iconValue;
  final int color;
  final double target;

  /// AD 'yyyy-mm-dd', or null for no date.
  final String? targetDate;

  /// Epoch milliseconds.
  final int createdAt;
  final bool archived;

  const Goal({
    required this.id,
    this.ledgerId = kPersonalLedgerId,
    required this.name,
    this.iconType = kAccountIconTypeIcon,
    this.iconValue = '',
    this.color = 0,
    required this.target,
    this.targetDate,
    this.createdAt = 0,
    this.archived = false,
  });

  /// [targetDate] is cleared by passing null.
  Goal copyWith({
    String? ledgerId,
    String? name,
    String? iconType,
    String? iconValue,
    int? color,
    double? target,
    Object? targetDate = _unchanged,
    bool? archived,
  }) => Goal(
    id: id,
    ledgerId: ledgerId ?? this.ledgerId,
    name: name ?? this.name,
    iconType: iconType ?? this.iconType,
    iconValue: iconValue ?? this.iconValue,
    color: color ?? this.color,
    target: target ?? this.target,
    targetDate: identical(targetDate, _unchanged)
        ? this.targetDate
        : targetDate as String?,
    createdAt: createdAt,
    archived: archived ?? this.archived,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'ledgerId': ledgerId,
    'name': name,
    'iconType': iconType,
    'iconValue': iconValue,
    'color': color,
    'target': target,
    'targetDate': targetDate,
    'createdAt': createdAt,
    'archived': archived,
  };

  factory Goal.fromJson(Map<String, dynamic> json) => Goal(
    id: '${json['id'] ?? ''}',
    ledgerId: ledgerIdFromJson(json['ledgerId']),
    name: '${json['name'] ?? ''}',
    iconType: json['iconType'] == kAccountIconTypeEmoji
        ? kAccountIconTypeEmoji
        : kAccountIconTypeIcon,
    iconValue: '${json['iconValue'] ?? ''}',
    color: json['color'] is int ? json['color'] as int : 0,
    target: json['target'] is num ? (json['target'] as num).toDouble() : 0,
    targetDate: optionalIsoDate(json['targetDate']),
    createdAt: json['createdAt'] is int ? json['createdAt'] as int : 0,
    archived: json['archived'] == true,
  );

  @override
  bool operator ==(Object other) =>
      other is Goal &&
      other.id == id &&
      other.ledgerId == ledgerId &&
      other.name == name &&
      other.iconType == iconType &&
      other.iconValue == iconValue &&
      other.color == color &&
      other.target == target &&
      other.targetDate == targetDate &&
      other.createdAt == createdAt &&
      other.archived == archived;

  @override
  int get hashCode => Object.hash(
    id,
    ledgerId,
    name,
    iconType,
    iconValue,
    color,
    target,
    targetDate,
    createdAt,
    archived,
  );
}

/// Money put into a goal, or taken out (negative [amount]).
class GoalMove {
  final String id;
  final String goalId;
  final double amount;

  /// Epoch milliseconds.
  final int date;
  final String note;

  const GoalMove({
    required this.id,
    required this.goalId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(date);

  Map<String, dynamic> toJson() => {
    'id': id,
    'goalId': goalId,
    'amount': amount,
    'date': date,
    'note': note,
  };

  factory GoalMove.fromJson(Map<String, dynamic> json) => GoalMove(
    id: '${json['id'] ?? ''}',
    goalId: '${json['goalId'] ?? ''}',
    amount: json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
    date: json['date'] is int ? json['date'] as int : 0,
    note: '${json['note'] ?? ''}',
  );

  @override
  bool operator ==(Object other) =>
      other is GoalMove &&
      other.id == id &&
      other.goalId == goalId &&
      other.amount == amount &&
      other.date == date &&
      other.note == note;

  @override
  int get hashCode => Object.hash(id, goalId, amount, date, note);
}

/// Optional merchant names are stored trimmed. Empty (or non-string) values
/// become null so old backups and hand-edited files stay lenient.
String? normalizedMerchant(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

class Repayment {
  final String id;
  final double amount;
  final int date;
  final String note;

  const Repayment({
    required this.id,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'date': date,
    'note': note,
  };

  factory Repayment.fromJson(Map<String, dynamic> json) => Repayment(
        id: '${json['id'] ?? ''}',
    amount: json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
        date: json['date'] is int
            ? json['date'] as int
            : DateTime.now().millisecondsSinceEpoch,
        note: '${json['note'] ?? ''}',
      );
}

/// Extra money lent later to the same person (top-up).
/// Same shape as a repayment, opposite direction.
class Topup {
  final String id;
  final double amount;
  final int date;
  final String note;

  const Topup({
    required this.id,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'date': date,
    'note': note,
  };

  factory Topup.fromJson(Map<String, dynamic> json) => Topup(
        id: '${json['id'] ?? ''}',
    amount: json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
        date: json['date'] is int
            ? json['date'] as int
            : DateTime.now().millisecondsSinceEpoch,
        note: '${json['note'] ?? ''}',
      );
}

/// One-time nudge for a lent/borrowed entry, as epoch millis.
/// 0 (or missing) means off. Pre-one-time versions stored repeating
/// schedules ('daily' etc) - those are honored once, tomorrow at 9 AM.
int _legacyRemindAt(Object? v) {
  if (v != 'daily' && v != 'weekly' && v != 'monthly') return 0;
  final now = DateTime.now();
  return DateTime(
    now.year,
    now.month,
    now.day,
    9,
  ).add(const Duration(days: 1)).millisecondsSinceEpoch;
}

class Loan {
  final String id;
  final String person;
  final double lent;
  final int dateLent;
  final int? dueDate;
  final String note;
  final List<Repayment> repayments;
  final List<Topup> topups;

  /// 'lent' (you gave) or 'borrowed' (you took). Same math both ways:
  /// pending = principal - repaid.
  final String kind;

  /// One-time reminder moment as epoch millis. 0 = off.
  final int remindAt;

  /// Whose books this loan belongs to.
  final String ledgerId;

  /// Id of the transaction this loan was split from ("Split with"), or null
  /// for an ordinary loan. Old data and peers without the field read null.
  final String? splitOf;

  const Loan({
    required this.id,
    required this.person,
    required this.lent,
    required this.dateLent,
    this.dueDate,
    this.note = '',
    this.repayments = const [],
    this.topups = const [],
    this.kind = 'lent',
    this.remindAt = 0,
    this.ledgerId = kPersonalLedgerId,
    this.splitOf,
  });

  bool get isBorrowed => kind == 'borrowed';

  double get returned => sumMoney(repayments.map((r) => r.amount));
  double get extraLent => sumMoney(topups.map((t) => t.amount));
  double get totalLent => sumMoney([lent, extraLent]);
  double get pending => roundMoney(totalLent - returned);
  bool get settled => moneyCents(pending) <= 0;

  Loan copyWith({
    String? ledgerId,
    String? person,
    double? lent,
    int? dateLent,
    String? note,
    List<Repayment>? repayments,
    List<Topup>? topups,
    int? remindAt,
    String? kind,
    String? splitOf,
    bool clearSplitOf = false,
  }) =>
      Loan(
        id: id,
        person: person ?? this.person,
        lent: lent ?? this.lent,
        dateLent: dateLent ?? this.dateLent,
        dueDate: dueDate,
        note: note ?? this.note,
        repayments: repayments ?? this.repayments,
        topups: topups ?? this.topups,
        kind: kind ?? this.kind,
        remindAt: remindAt ?? this.remindAt,
        ledgerId: ledgerId ?? this.ledgerId,
        splitOf: clearSplitOf ? null : (splitOf ?? this.splitOf),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'person': person,
        'lent': lent,
        'dateLent': dateLent,
        'dueDate': dueDate,
        'note': note,
        'repayments': repayments.map((r) => r.toJson()).toList(),
        'topups': topups.map((t) => t.toJson()).toList(),
        'kind': kind,
        'remindAt': remindAt,
        'ledgerId': ledgerId,
        if (splitOf != null) 'splitOf': splitOf,
      };

  factory Loan.fromJson(Map<String, dynamic> json) => Loan(
        id: '${json['id'] ?? ''}',
        person: '${json['person'] ?? ''}',
        lent: json['lent'] is num ? (json['lent'] as num).toDouble() : 0,
        dateLent: json['dateLent'] is int
            ? json['dateLent'] as int
            : DateTime.now().millisecondsSinceEpoch,
        dueDate: json['dueDate'] is int ? json['dueDate'] as int : null,
        note: '${json['note'] ?? ''}',
        kind: json['kind'] == 'borrowed' ? 'borrowed' : 'lent',
        remindAt: json['remindAt'] is int
            ? json['remindAt'] as int
            : _legacyRemindAt(json['remindFreq']),
        repayments: json['repayments'] is List
            ? (json['repayments'] as List)
                .whereType<Map<String, dynamic>>()
                .map(Repayment.fromJson)
                .toList()
            : const [],
        topups: json['topups'] is List
            ? (json['topups'] as List)
                .whereType<Map<String, dynamic>>()
                .map(Topup.fromJson)
                .toList()
            : const [],
        ledgerId: ledgerIdFromJson(json['ledgerId']),
        splitOf: json['splitOf'] is String && (json['splitOf'] as String).isNotEmpty
            ? json['splitOf'] as String
            : null,
      );
}

/// One other person's part of a split transaction.
class SplitPart {
  final String person;
  final double amount;
  const SplitPart(this.person, this.amount);
}

/// An event pot (trekking, outing...). Expenses can be tagged with one
/// to see what a whole trip cost.
class Project {
  final String id;
  final String name;
  final String note;
  final int created;
  final int icon;
  final int color;

  const Project({
    required this.id,
    required this.name,
    this.note = '',
    required this.created,
    this.icon = 0,
    this.color = 0xFF009688,
  });

  /// Event creation time in epoch milliseconds (persisted as `created`).
  int get createdAt => created;

  IconData get iconData =>
      resolveStoredIcon(icon, fallback: Icons.calendar_month_outlined);

  Color get colorValue => Color(color);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'note': note,
        'created': created,
        'icon': icon,
        'color': color,
      };

  factory Project.fromJson(Map<String, dynamic> json) => Project(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? 'Event'}',
        note: '${json['note'] ?? ''}',
        created: json['created'] is int
            ? json['created'] as int
            : DateTime.now().millisecondsSinceEpoch,
        icon: json['icon'] is int ? json['icon'] as int : 0,
    color: json['color'] is int ? json['color'] as int : 0xFF009688,
      );
}

List<String> _stringList(Object? raw) {
  if (raw is List) return raw.map((v) => '$v').toList();
  if (raw is String && raw.isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.map((v) => '$v').toList();
    } catch (_) {}
  }
  return const [];
}

/// Whole database as one portable JSON document.
/// Sync (file or WiFi) always exchanges a Snapshot, never the live DB.
class Snapshot {
  final int version;
  final String updatedAt; // ISO-8601 UTC
  final String deviceId;
  final String deviceName;
  final String userName; // display name; '' when absent (older exports)
  final String displayName; // current name field; falls back to userName
  final String avatarStyle; // initial | character | emoji | photo
  final String avatarPreviousStyle; // non-photo style to restore on removal
  final String avatarCharacterId;
  final String avatarEmoji;
  final String avatarPhotoPath;

  /// Original gallery image plus the framing used to render the 512px PNG.
  /// Both are exported so a restore can re-edit the crop.
  final String avatarPhotoOriginalPath;
  final double avatarPhotoScale;
  final double avatarPhotoOffsetX;
  final double avatarPhotoOffsetY;
  final String ringColor;

  /// Most-recently-used account icon keys and emoji (max ten each).
  final List<String> recentAccountIcons;
  final List<String> recentAccountEmoji;
  final List<Category> categories;
  final List<Account> accounts;
  final List<Ledger> ledgers;
  final List<Txn> transactions;
  final List<Loan> loans;
  final List<Project> projects;

  /// Additive: written only when non-empty; old backups decode to none.
  final List<Bill> bills;

  /// Additive, as [bills]: savings goals and the moves in and out of them.
  final List<Goal> goals;
  final List<GoalMove> goalMoves;

  /// Phone-local bill groups. Additive: old backups decode to an empty list.
  /// They travel in backups only, never in sync revisions.
  final List<Group> groups;

  /// The owner's group types; empty while they are the built-in ones.
  final List<GroupKind> groupKinds;

  /// Phone-local QR cards. Image bytes stay on the phone; only metadata and
  /// the file path travel in backups. Old backups decode to an empty list.
  final List<QrCard> qrCards;

  /// Bank messages already dealt with, as codes. In backups only.
  final List<CaptureRecord> captures;

  /// Setting carried in backups so a restore returns to the same books.
  /// Empty means the default ledger (older backups).
  final String currentLedgerId;

  /// How the app looks (theme, accent, font). Additive: empty in older
  /// backups, which then change nothing. In backups only, never in sync.
  final Map<String, dynamic> appearance;

  const Snapshot({
    required this.version,
    required this.updatedAt,
    required this.deviceId,
    required this.deviceName,
    this.userName = '',
    this.displayName = '',
    this.avatarStyle = 'initial',
    this.avatarPreviousStyle = 'initial',
    this.avatarCharacterId = '5',
    this.avatarEmoji = '',
    this.avatarPhotoPath = '',
    this.avatarPhotoOriginalPath = '',
    this.avatarPhotoScale = 1,
    this.avatarPhotoOffsetX = 0,
    this.avatarPhotoOffsetY = 0,
    this.ringColor = 'coral',
    this.recentAccountIcons = const [],
    this.recentAccountEmoji = const [],
    required this.categories,
    this.accounts = const [],
    this.ledgers = const [],
    required this.transactions,
    required this.loans,
    required this.projects,
    this.bills = const [],
    this.goals = const [],
    this.goalMoves = const [],
    this.groups = const [],
    this.groupKinds = const [],
    this.qrCards = const [],
    this.captures = const [],
    this.currentLedgerId = '',
    this.appearance = const {},
  });

  Map<String, dynamic> toJson() => {
        'version': version,
        'updatedAt': updatedAt,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'userName': userName,
        'displayName': displayName.isEmpty ? userName : displayName,
        'avatarStyle': avatarStyle,
        'avatarPreviousStyle': avatarPreviousStyle,
        'avatarCharacterId': avatarCharacterId,
        'avatarEmoji': avatarEmoji,
        'avatarPhotoPath': avatarPhotoPath,
        'avatarPhotoOriginalPath': avatarPhotoOriginalPath,
        'avatarPhotoScale': avatarPhotoScale,
        'avatarPhotoOffsetX': avatarPhotoOffsetX,
        'avatarPhotoOffsetY': avatarPhotoOffsetY,
        'ringColor': ringColor,
        'recentAccountIcons': recentAccountIcons,
        'recentAccountEmoji': recentAccountEmoji,
        'categories': categories.map((c) => c.toJson()).toList(),
        'accounts': accounts.map((a) => a.toJson()).toList(),
        'ledgers': ledgers.map((l) => l.toJson()).toList(),
        'transactions': transactions.map((t) => t.toJson()).toList(),
        'loans': loans.map((l) => l.toJson()).toList(),
        'projects': projects.map((p) => p.toJson()).toList(),
        if (bills.isNotEmpty) 'bills': bills.map((b) => b.toJson()).toList(),
        if (goals.isNotEmpty) 'goals': goals.map((g) => g.toJson()).toList(),
        if (goalMoves.isNotEmpty)
          'goalMoves': goalMoves.map((m) => m.toJson()).toList(),
        'groups': groups.map((g) => g.toJson()).toList(),
        if (groupKinds.isNotEmpty)
          'groupKinds': groupKinds.map((k) => k.toJson()).toList(),
        'qrCards': qrCards.map((c) => c.toJson()).toList(),
        if (captures.isNotEmpty)
          'captures': captures.map((c) => c.toJson()).toList(),
        'currentLedgerId': currentLedgerId,
        if (appearance.isNotEmpty) 'appearance': appearance,
      };

  /// Profile fields as a settings payload for import and Link-to-PC sync.
  Map<String, dynamic> avatarSettings() => {
        'displayName': displayName.isEmpty ? userName : displayName,
        'avatarStyle': avatarStyle,
        'avatarPreviousStyle': avatarPreviousStyle,
        'avatarCharacterId': avatarCharacterId,
        'avatarEmoji': avatarEmoji,
        'avatarPhotoPath': avatarPhotoPath,
        'avatarPhotoOriginalPath': avatarPhotoOriginalPath,
        'avatarPhotoScale': avatarPhotoScale,
        'avatarPhotoOffsetX': avatarPhotoOffsetX,
        'avatarPhotoOffsetY': avatarPhotoOffsetY,
        'ringColor': ringColor,
        'recentAccountIcons': jsonEncode(recentAccountIcons),
        'recentAccountEmoji': jsonEncode(recentAccountEmoji),
      };

  factory Snapshot.fromJson(Map<String, dynamic> json) {
    List<T> listOf<T>(Object? v, T Function(Map<String, dynamic>) f) {
      if (v is! List) return <T>[];
      return v.whereType<Map<String, dynamic>>().map(f).toList();
    }

    return Snapshot(
      version: json['version'] is int ? json['version'] as int : 1,
      updatedAt: '${json['updatedAt'] ?? ''}',
      deviceId: '${json['deviceId'] ?? ''}',
      deviceName: '${json['deviceName'] ?? 'device'}',
      userName: '${json['userName'] ?? ''}',
      // Old backups have none of these fields: they restore with the Initial
      // avatar and the coral ring, and the old userName remains the name.
      displayName: '${json['displayName'] ?? json['userName'] ?? ''}',
      avatarStyle: '${json['avatarStyle'] ?? 'initial'}',
      avatarPreviousStyle: '${json['avatarPreviousStyle'] ?? 'initial'}',
      avatarCharacterId: '${json['avatarCharacterId'] ?? '5'}',
      avatarEmoji: '${json['avatarEmoji'] ?? ''}',
      avatarPhotoPath: '${json['avatarPhotoPath'] ?? ''}',
      avatarPhotoOriginalPath: '${json['avatarPhotoOriginalPath'] ?? ''}',
      avatarPhotoScale: (json['avatarPhotoScale'] is num)
          ? (json['avatarPhotoScale'] as num).toDouble()
          : 1,
      avatarPhotoOffsetX: (json['avatarPhotoOffsetX'] is num)
          ? (json['avatarPhotoOffsetX'] as num).toDouble()
          : 0,
      avatarPhotoOffsetY: (json['avatarPhotoOffsetY'] is num)
          ? (json['avatarPhotoOffsetY'] as num).toDouble()
          : 0,
      ringColor: '${json['ringColor'] ?? 'coral'}',
      recentAccountIcons: _stringList(json['recentAccountIcons']),
      recentAccountEmoji: _stringList(json['recentAccountEmoji']),
      categories: listOf(json['categories'], Category.fromJson),
      accounts: listOf(json['accounts'], Account.fromJson),
      // Old backups carry neither ledgers nor ledgerId: the lenient decoders
      // seed Personal + Business and put every entry in Personal.
      ledgers: normalizeLedgers(listOf(json['ledgers'], Ledger.fromJson)),
      transactions: listOf(json['transactions'], Txn.fromJson),
      loans: listOf(json['loans'], Loan.fromJson),
      projects: listOf(json['projects'], Project.fromJson),
      bills: listOf(json['bills'], Bill.fromJson),
      goals: listOf(json['goals'], Goal.fromJson),
      goalMoves: listOf(json['goalMoves'], GoalMove.fromJson),
      // Missing in older exports, so old backups stay importable.
      groups: listOf(json['groups'], Group.fromJson),
      groupKinds: decodeGroupKinds(json['groupKinds']),
      qrCards: listOf(json['qrCards'], QrCard.fromJson),
      captures: decodeCaptures(json['captures']),
      currentLedgerId: '${json['currentLedgerId'] ?? ''}',
      appearance: json['appearance'] is Map<String, dynamic>
          ? json['appearance'] as Map<String, dynamic>
          : const {},
    );
  }

  String encode() => jsonEncode(toJson());

  static Snapshot decode(String raw) =>
      Snapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  DateTime get updatedAtTime =>
      DateTime.tryParse(updatedAt) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}