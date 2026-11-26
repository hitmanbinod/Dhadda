import 'dart:convert';

import 'package:flutter/material.dart';

/// Currency shown across the app. Single-user MVP: one fixed symbol.
const kCurrencySymbol = '\u20B9';

/// Snapshot file-format version. Bump if fields change incompatibly.
const kSnapshotVersion = 1;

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

  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.budget = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'budget': budget,
      };

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? 'Other'}',
        icon: json['icon'] is int
            ? json['icon'] as int
            : Icons.category.codePoint,
        color:
            json['color'] is int ? json['color'] as int : 0xFF607D8B,
        budget: json['budget'] is num
            ? (json['budget'] as num).toDouble()
            : 0,
      );

  /// Display icon: the stored pick wins, legacy ids fall back
  /// to their original icon.
  IconData get iconData {
    for (final i in kIconChoices) {
      if (i.codePoint == icon) return i;
    }
    switch (id) {
      case 'food':
        return Icons.restaurant;
      case 'travel':
        return Icons.directions_bus;
      case 'rent':
        return Icons.home;
      case 'shopping':
        return Icons.shopping_bag;
      case 'bills':
        return Icons.receipt_long;
      case 'health':
        return Icons.favorite;
      default:
        return Icons.category;
    }
  }

  Color get colorValue => Color(color);
}

/// Added after v1.0: existing installs receive it via migration in load().
Category fuelDefault() => Category(
      id: 'fuel',
      name: 'Fuel',
      icon: Icons.local_gas_station.codePoint,
      color: 0xFF795548,
    );

List<Category> defaultCategories() => [
      Category(
          id: 'food',
          name: 'Food',
          icon: Icons.restaurant.codePoint,
          color: 0xFFEF6C00),
      Category(
          id: 'travel',
          name: 'Travel',
          icon: Icons.directions_bus.codePoint,
          color: 0xFF1565C0),
      fuelDefault(),
      Category(
          id: 'rent',
          name: 'Rent',
          icon: Icons.home.codePoint,
          color: 0xFF6A1B9A),
      Category(
          id: 'shopping',
          name: 'Shopping',
          icon: Icons.shopping_bag.codePoint,
          color: 0xFFC2185B),
      Category(
          id: 'bills',
          name: 'Bills',
          icon: Icons.receipt_long.codePoint,
          color: 0xFF00838F),
      Category(
          id: 'health',
          name: 'Health',
          icon: Icons.favorite.codePoint,
          color: 0xFF2E7D32),
      Category(
          id: 'other',
          name: 'Other',
          icon: Icons.category.codePoint,
          color: 0xFF607D8B),
    ];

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

/// Whose books an entry belongs to. Deliberately separate from [Account],
/// which is the legacy payment-method record (Cash/Bank/Card/E-wallet).
/// [createdAt] is epoch milliseconds; 0 for the deterministic seeds.
class Ledger {
  final String id;
  final String name;
  final bool isDefault;
  final int sortOrder;
  final int createdAt;

  /// Icon code point chosen for custom accounts; 0 falls back to person.
  final int icon;

  /// Monthly budgets for this book, keyed by category id.
  final Map<String, double> budgets;

  const Ledger({
    required this.id,
    required this.name,
    this.isDefault = false,
    this.sortOrder = 0,
    this.createdAt = 0,
    this.icon = 0,
    this.budgets = const {},
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isDefault': isDefault,
        'sortOrder': sortOrder,
        'createdAt': createdAt,
        'icon': icon,
        'budgets': budgets,
      };

  factory Ledger.fromJson(Map<String, dynamic> json) {
    final raw = json['budgets'];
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
      budgets: budgets,
    );
  }

  Ledger copyWith({
    String? name,
    bool? isDefault,
    int? sortOrder,
    int? createdAt,
    int? icon,
    Map<String, double>? budgets,
  }) =>
      Ledger(
        id: id,
        name: name ?? this.name,
        isDefault: isDefault ?? this.isDefault,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt ?? this.createdAt,
        icon: icon ?? this.icon,
        budgets: budgets ?? this.budgets,
      );

  IconData get iconData {
    if (icon != 0) {
      for (final choice in kIconChoices) {
        if (choice.codePoint == icon) return choice;
      }
    }
    return isDefault && id == kBusinessLedgerId
        ? Icons.work_outline
        : Icons.person_outline;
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
      _sameBudgets(other.budgets, budgets);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        isDefault,
        sortOrder,
        createdAt,
        icon,
        Object.hashAllUnordered(budgets.entries.map(
          (e) => Object.hash(e.key, e.value),
        )),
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
        icon: Icons.person_outline.codePoint,
      ),
      Ledger(
        id: kBusinessLedgerId,
        name: 'Business',
        sortOrder: 1,
        icon: Icons.work_outline.codePoint,
      ),
    ];

bool isBuiltInLedgerId(String id) =>
    id == kPersonalLedgerId || id == kBusinessLedgerId;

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
    out.add(l);
  }
  for (final builtIn in defaultLedgers()) {
    final i = out.indexWhere((l) => l.id == builtIn.id);
    if (i < 0) {
      out.add(builtIn);
    } else {
      // Keep a renamed built-in's name, but restore its invariant flags.
      out[i] = Ledger(
        id: builtIn.id,
        name: out[i].name,
        isDefault: builtIn.isDefault,
        sortOrder: builtIn.sortOrder,
        createdAt: out[i].createdAt,
        icon: out[i].icon == 0 ? builtIn.icon : out[i].icon,
        budgets: out[i].budgets,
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
  });

  /// The account to use for display/grouping, with a deterministic fallback
  /// for legacy entries that predate accounts.
  String get effectiveAccountId =>
      accountId.isEmpty ? accountIdForMode(mode) : accountId;

  bool get isExpense => type == 'expense';
  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(date);

  Txn copyWith({String? ledgerId}) => Txn(
        id: id,
        type: type,
        amount: amount,
        categoryId: categoryId,
        date: date,
        note: note,
        mode: mode,
        accountId: accountId,
        projectId: projectId,
        ledgerId: ledgerId ?? this.ledgerId,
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
      };

  factory Txn.fromJson(Map<String, dynamic> json) => Txn(
        id: '${json['id'] ?? ''}',
        type: json['type'] == 'income' ? 'income' : 'expense',
        amount:
            json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
        categoryId: '${json['categoryId'] ?? 'other'}',
        date: json['date'] is int
            ? json['date'] as int
            : DateTime.now().millisecondsSinceEpoch,
        note: '${json['note'] ?? ''}',
        mode: '${json['mode'] ?? 'cash'}',
        accountId: '${json['accountId'] ?? ''}',
        projectId: '${json['projectId'] ?? ''}',
        ledgerId: ledgerIdFromJson(json['ledgerId']),
      );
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

  Map<String, dynamic> toJson() =>
      {'id': id, 'amount': amount, 'date': date, 'note': note};

  factory Repayment.fromJson(Map<String, dynamic> json) => Repayment(
        id: '${json['id'] ?? ''}',
        amount:
            json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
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

  Map<String, dynamic> toJson() =>
      {'id': id, 'amount': amount, 'date': date, 'note': note};

  factory Topup.fromJson(Map<String, dynamic> json) => Topup(
        id: '${json['id'] ?? ''}',
        amount:
            json['amount'] is num ? (json['amount'] as num).toDouble() : 0,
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
  return DateTime(now.year, now.month, now.day, 9)
      .add(const Duration(days: 1))
      .millisecondsSinceEpoch;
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
  });

  bool get isBorrowed => kind == 'borrowed';

  double get returned =>
      repayments.fold(0, (sum, r) => sum + r.amount);
  double get extraLent =>
      topups.fold(0, (sum, t) => sum + t.amount);
  double get totalLent => lent + extraLent;
  double get pending => totalLent - returned;
  bool get settled => pending <= 0.005;

  Loan copyWith({String? ledgerId}) => Loan(
        id: id,
        person: person,
        lent: lent,
        dateLent: dateLent,
        dueDate: dueDate,
        note: note,
        repayments: repayments,
        topups: topups,
        kind: kind,
        remindAt: remindAt,
        ledgerId: ledgerId ?? this.ledgerId,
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
      );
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

  IconData get iconData {
    for (final i in kIconChoices) {
      if (i.codePoint == icon) return i;
    }
    return Icons.event;
  }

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
        color: json['color'] is int
            ? json['color'] as int
            : 0xFF009688,
      );
}

/// Whole database as one portable JSON document.
/// Sync (file or WiFi) always exchanges a Snapshot, never the live DB.
class Snapshot {
  final int version;
  final String updatedAt; // ISO-8601 UTC
  final String deviceId;
  final String deviceName;
  final String userName; // display name; '' when absent (older exports)
  final List<Category> categories;
  final List<Account> accounts;
  final List<Ledger> ledgers;
  final List<Txn> transactions;
  final List<Loan> loans;
  final List<Project> projects;
  /// Setting carried in backups so a restore returns to the same books.
  /// Empty means the default ledger (older backups).
  final String currentLedgerId;

  const Snapshot({
    required this.version,
    required this.updatedAt,
    required this.deviceId,
    required this.deviceName,
    this.userName = '',
    required this.categories,
    this.accounts = const [],
    this.ledgers = const [],
    required this.transactions,
    required this.loans,
    required this.projects,
    this.currentLedgerId = '',
  });

  Map<String, dynamic> toJson() => {
        'version': version,
        'updatedAt': updatedAt,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'userName': userName,
        'categories': categories.map((c) => c.toJson()).toList(),
        'accounts': accounts.map((a) => a.toJson()).toList(),
        'ledgers': ledgers.map((l) => l.toJson()).toList(),
        'transactions': transactions.map((t) => t.toJson()).toList(),
        'loans': loans.map((l) => l.toJson()).toList(),
        'projects': projects.map((p) => p.toJson()).toList(),
        'currentLedgerId': currentLedgerId,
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
      categories: listOf(json['categories'], Category.fromJson),
      accounts: listOf(json['accounts'], Account.fromJson),
      // Old backups carry neither ledgers nor ledgerId: the lenient decoders
      // seed Personal + Business and put every entry in Personal.
      ledgers: normalizeLedgers(listOf(json['ledgers'], Ledger.fromJson)),
      transactions: listOf(json['transactions'], Txn.fromJson),
      loans: listOf(json['loans'], Loan.fromJson),
      projects: listOf(json['projects'], Project.fromJson),
      currentLedgerId: '${json['currentLedgerId'] ?? ''}',
    );
  }

  String encode() => jsonEncode(toJson());

  static Snapshot decode(String raw) =>
      Snapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  DateTime get updatedAtTime =>
      DateTime.tryParse(updatedAt) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}