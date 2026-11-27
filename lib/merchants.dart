// Merchant suggestions are local-only, offline-first data. Each expense keeps
// its own trimmed merchant name (see Txn.merchant); this store only remembers
// usage counts and recency so the Add form can suggest names without a network
// call. Names are de-duplicated case-insensitively via [Merchant.key].
import 'dart:convert';

/// Normalised key used for case-insensitive de-duplication.
String merchantKey(String value) => value.trim().toLowerCase();

class Merchant {
  final String name; // trimmed display spelling, newest use wins
  final int lastUsedAt; // epoch millis
  final int useCount;

  const Merchant({
    required this.name,
    required this.lastUsedAt,
    required this.useCount,
  });

  String get key => merchantKey(name);

  Map<String, dynamic> toJson() => {
    'name': name,
    'lastUsedAt': lastUsedAt,
    'useCount': useCount,
  };

  factory Merchant.fromJson(Map<String, dynamic> json) {
    final name = '${json['name'] ?? ''}'.trim();
    final count = json['useCount'];
    final used = json['lastUsedAt'];
    return Merchant(
      name: name,
      lastUsedAt: used is int ? used : 0,
      useCount:
          count is int && count > 0 ? count : (name.isEmpty ? 0 : 1),
    );
  }
}

/// Pure helpers shared by [ExpenseStore] and the merchant field widget.
class MerchantStore {
  /// Decodes the persisted JSON list, dropping empty/invalid names and
  /// merging case-insensitive duplicates (newest spelling and use wins).
  static List<Merchant> decode(Object? raw) {
    if (raw is! String || raw.isEmpty) return const [];
    List<Object?> decoded;
    try {
      decoded = jsonDecode(raw) as List<Object?>;
    } catch (_) {
      return const [];
    }
    final merged = <String, Merchant>{};
    for (final item in decoded) {
      if (item is! Map<String, dynamic>) continue;
      final m = Merchant.fromJson(item);
      if (m.name.isEmpty) continue;
      final key = m.key;
      final old = merged[key];
      if (old == null) {
        merged[key] = m;
      } else {
        merged[key] = Merchant(
          name: m.lastUsedAt >= old.lastUsedAt ? m.name : old.name,
          lastUsedAt: m.lastUsedAt > old.lastUsedAt
              ? m.lastUsedAt
              : old.lastUsedAt,
          useCount: old.useCount + m.useCount,
        );
      }
    }
    return _sorted(merged.values);
  }

  static String encode(Iterable<Merchant> merchants) =>
      jsonEncode(merchants.map((m) => m.toJson()).toList());

  /// Most recently used first; ties fall back to use count, then name so the
  /// order is deterministic across restarts.
  static List<Merchant> mostRecent(Iterable<Merchant> merchants, {int limit = 8}) =>
      _sorted(merchants).take(limit).toList();

  /// Prefix matches come first, then substring matches. The query is trimmed
  /// and matched case-insensitively; results are capped at [limit].
  static List<Merchant> suggestions(
    Iterable<Merchant> merchants,
    String query, {
    int limit = 4,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final prefix = <Merchant>[];
    final contains = <Merchant>[];
    for (final m in _sorted(merchants)) {
      if (m.key.startsWith(q)) {
        prefix.add(m);
      } else if (m.key.contains(q)) {
        contains.add(m);
      }
      if (prefix.length + contains.length >= limit) break;
    }
    return [...prefix, ...contains].take(limit).toList();
  }

  static List<Merchant> _sorted(Iterable<Merchant> merchants) {
    final list = merchants.toList();
    list.sort((a, b) {
      final byDate = b.lastUsedAt.compareTo(a.lastUsedAt);
      if (byDate != 0) return byDate;
      final byCount = b.useCount.compareTo(a.useCount);
      if (byCount != 0) return byCount;
      return a.key.compareTo(b.key);
    });
    return list;
  }
}
