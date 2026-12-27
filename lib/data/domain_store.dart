// Persistence boundary for Dhadda domain data (Phase 2).
//
// UI/store code talks only to [DomainStore]. Two backends implement it:
//   - PrefsDomainStore: the Phase 0/1 JSON-in-SharedPreferences behavior,
//     kept for Flutter Web (and as the degraded fallback).
//   - DriftDomainStore: SQLite via Drift, used on Android/desktop.
// Provider/ChangeNotifier and ExpenseStore's public API are unchanged.
import 'dart:convert';

import '../models.dart';
import '../sync/capture_sort.dart' show CaptureRecord, decodeCaptures;

export '../sync/capture_sort.dart' show CaptureRecord;

/// An entry made from a message, with the revision to store it under.
typedef CapturedEntry = ({Txn txn, int rev, String by});

/// A loan, with the revision to store it under.
typedef RevisedLoan = ({Loan loan, int rev, String by});

/// The revision of one record kept inside another (a loan's top-ups).
typedef RevisedRecord = ({String type, String id, int rev, String by});

/// The four domain collections as one portable unit. Field-for-field the same
/// content as a Snapshot's collections (but without sync metadata).
class DomainData {
  final List<Category> categories;
  final List<Account> accounts;
  final List<Ledger> ledgers;
  final List<Txn> transactions;
  final List<Loan> loans;
  final List<Project> projects;

  /// Optional so existing callers stay unchanged.
  final List<Bill> bills;

  /// Savings goals and their moves. Optional, as [bills].
  final List<Goal> goals;
  final List<GoalMove> goalMoves;

  /// Phone-local bill groups. Optional so existing callers stay unchanged.
  final List<Group> groups;

  /// Phone-local QR cards. Optional so existing callers stay unchanged.
  final List<QrCard> qrCards;

  /// Phone-local codes of bank messages already dealt with.
  final List<CaptureRecord> captures;

  const DomainData({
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
    this.qrCards = const [],
    this.captures = const [],
  });

  factory DomainData.empty() => const DomainData(
    categories: [],
    transactions: [],
    loans: [],
    projects: [],
  );

  DomainSummary summarize() {
    var txnTotal = 0.0;
    for (final t in transactions) {
      txnTotal += t.amount;
    }
    var loanPending = 0.0;
    for (final l in loans) {
      loanPending += l.pending;
    }
    var billTotal = 0.0;
    for (final b in bills) {
      billTotal += b.amount;
    }
    var moveTotal = 0.0;
    for (final m in goalMoves) {
      moveTotal += m.amount;
    }
    return DomainSummary(
      billCount: bills.length,
      billAmountSum: billTotal,
      goalCount: goals.length,
      goalMoveCount: goalMoves.length,
      goalMoveSum: moveTotal,
      categoryCount: categories.length,
      transactionCount: transactions.length,
      loanCount: loans.length,
      projectCount: projects.length,
      txnAmountSum: txnTotal,
      loanPendingSum: loanPending,
      categoryOrder: [for (final c in categories) c.id],
      transactionIds: [for (final t in transactions) t.id],
    );
  }
}

/// Deterministic fingerprint of domain state, used to verify migrations and
/// import/export round-trips. Exact double sums (no rounding) so any dropped
/// or altered record changes the summary.
class DomainSummary {
  final int categoryCount;
  final int transactionCount;
  final int loanCount;
  final int projectCount;
  final double txnAmountSum;
  final double loanPendingSum;
  final List<String> categoryOrder;
  final List<String> transactionIds;
  final int billCount;
  final double billAmountSum;
  final int goalCount;
  final int goalMoveCount;
  final double goalMoveSum;

  const DomainSummary({
    this.billCount = 0,
    this.billAmountSum = 0,
    this.goalCount = 0,
    this.goalMoveCount = 0,
    this.goalMoveSum = 0,
    required this.categoryCount,
    required this.transactionCount,
    required this.loanCount,
    required this.projectCount,
    required this.txnAmountSum,
    required this.loanPendingSum,
    required this.categoryOrder,
    required this.transactionIds,
  });

  bool matches(DomainSummary other) =>
      categoryCount == other.categoryCount &&
      transactionCount == other.transactionCount &&
      loanCount == other.loanCount &&
      projectCount == other.projectCount &&
      txnAmountSum == other.txnAmountSum &&
      loanPendingSum == other.loanPendingSum &&
      billCount == other.billCount &&
      billAmountSum == other.billAmountSum &&
      goalCount == other.goalCount &&
      goalMoveCount == other.goalMoveCount &&
      goalMoveSum == other.goalMoveSum &&
      _sameOrder(categoryOrder, other.categoryOrder) &&
      _sameOrder(transactionIds, other.transactionIds);

  static bool _sameOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Per-record sync revision: a logical counter plus the authoring device.
/// No wall-clock time participates in merge decisions (clocks may skew).
class RecordMeta {
  final int rev;
  final String by;
  const RecordMeta({required this.rev, required this.by});

  Map<String, dynamic> toJson() => {'rev': rev, 'by': by};

  factory RecordMeta.fromJson(Map<String, dynamic> j) => RecordMeta(
    rev: j['rev'] is int && (j['rev'] as int) >= 0 ? j['rev'] as int : 0,
    by: '${j['by'] ?? ''}',
  );
}

/// A deletion record. Retained indefinitely in Phase 4 (no tombstone GC):
/// it must outlive every peer that might still hold the deleted record.
class TombEntry {
  final String type;
  final String id;
  final int rev;
  final String by;
  const TombEntry({
    required this.type,
    required this.id,
    required this.rev,
    required this.by,
  });

  String get key => '$type/$id';

  Map<String, dynamic> toJson() => {'t': type, 'id': id, 'rev': rev, 'by': by};

  static TombEntry? tryParse(Object? v) {
    if (v is! Map<String, dynamic>) return null;
    final type = '${v['t'] ?? ''}';
    final id = '${v['id'] ?? ''}';
    final rev = v['rev'];
    if (type.isEmpty || id.isEmpty) return null;
    if (rev is! int || rev < 1) return null;
    return TombEntry(type: type, id: id, rev: rev, by: '${v['by'] ?? ''}');
  }
}

/// Backend contract. Multi-record writes must be atomic where the backend
/// supports transactions (Drift); single-key backends apply them as one write.
abstract class DomainStore {
  Future<DomainData> loadDomain();
  Future<void> replaceAll(DomainData data);
  Future<void> saveCategories(List<Category> categories);

  /// Default no-op keeps older test fakes source-compatible; real backends
  /// override it.
  Future<void> saveAccounts(List<Account> accounts) async {}

  /// Default no-op keeps older test fakes source-compatible; real backends
  /// override it.
  Future<void> saveLedgers(List<Ledger> ledgers) async {}

  /// Default no-op keeps older test fakes source-compatible. Bill groups are
  /// local-only, so no sync revision is written for them.
  Future<void> saveGroups(List<Group> groups) async {}

  /// Default no-op keeps older test fakes source-compatible. QR cards are
  /// local-only, so no sync revision is written for them.
  Future<void> saveQrCards(List<QrCard> cards) async {}

  /// Entries and the records of their messages, in one transaction where the
  /// backend has them: a process killed part-way leaves neither. [removed]
  /// entries are tombstoned and deleted first; [records] replace by id.
  Future<void> saveCaptured({
    List<CapturedEntry> entries = const [],
    List<CaptureRecord> records = const [],
    List<TombEntry> removed = const [],
  });
  /// A change to several entries and their split loans, all or nothing.
  /// [removed] and [removedLoans] are tombstoned before their rows go;
  /// [revived] names the tombstones that restored records drop; [meta] holds
  /// revisions written after the loans.
  Future<void> saveBatch({
    List<CapturedEntry> entries = const [],
    List<TombEntry> removed = const [],
    List<({String type, String id})> revived = const [],
    List<RevisedLoan> loans = const [],
    List<TombEntry> removedLoans = const [],
    List<RevisedRecord> meta = const [],
  });
  Future<void> saveTransactions(List<Txn> transactions);
  Future<void> upsertTransaction(Txn txn, {int? rev, String? by});
  Future<void> deleteTransaction(String id);
  Future<void> upsertLoan(Loan loan, {int? rev, String? by});
  Future<void> deleteLoan(String id);
  Future<void> upsertProject(Project project, {int? rev, String? by});
  Future<void> deleteProject(String id);
  Future<void> upsertBill(Bill bill, {int? rev, String? by});
  Future<void> deleteBill(String id);
  Future<void> upsertGoal(Goal goal, {int? rev, String? by});
  Future<void> deleteGoal(String id);
  Future<void> upsertGoalMove(GoalMove move, {int? rev, String? by});
  Future<void> deleteGoalMove(String id);
  Future<Map<String, int>> counts();
  Future<void> close();

  // ---- Phase 4 sync metadata (revisions + tombstones) ----

  /// All per-record revisions, keyed "type/id". Missing entries mean rev 0.
  Future<Map<String, RecordMeta>> loadRecordMeta();

  /// Upserts one record's revision.
  Future<void> saveRecordMeta(String type, String id, int rev, String by);

  Future<List<TombEntry>> loadTombstones();
  Future<void> saveTombstone(TombEntry tomb);
  Future<void> deleteTombstone(String type, String id);

  /// Drops every revision and every tombstone, returning the device to the
  /// rev-0 baseline.
  ///
  /// Used only by eraseAll. Without it a wiped device keeps the tombstones it
  /// recorded before the wipe and re-publishes them on the next sync, deleting
  /// records on peers that the user believed they had erased. It also resets
  /// the revisions the reseeded default categories inherit from replaceAll's
  /// per-id preservation, so a wiped device is not permanently outranked by a
  /// peer that still holds the pre-wipe history.
  Future<void> resetSyncMeta();

  /// Atomic v2 apply: domain rows (with revisions) + tombstones in one
  /// transaction where supported. Used by merge application.
  Future<void> applyV2({
    required DomainData data,
    required Map<String, RecordMeta> meta,
    required List<TombEntry> tombs,
  });
}

List<T> _decodeList<T>(String? raw, T Function(Map<String, dynamic>) fromJson) {
  if (raw == null || raw.isEmpty) return <T>[];
  try {
    final v = jsonDecode(raw);
    if (v is! List) return <T>[];
    return v.whereType<Map<String, dynamic>>().map(fromJson).toList();
  } catch (_) {
    return <T>[];
  }
}

List<Group> _decodeGroupsRaw(String? raw) {
  if (raw == null || raw.isEmpty) return <Group>[];
  try {
    return decodeGroups(jsonDecode(raw));
  } catch (_) {
    return <Group>[];
  }
}

List<QrCard> _decodeQrCardsRaw(String? raw) {
  if (raw == null || raw.isEmpty) return <QrCard>[];
  try {
    return decodeQrCards(jsonDecode(raw));
  } catch (_) {
    return <QrCard>[];
  }
}

List<CaptureRecord> _decodeCapturesRaw(String? raw) {
  if (raw == null || raw.isEmpty) return <CaptureRecord>[];
  try {
    return decodeCaptures(jsonDecode(raw));
  } catch (_) {
    return <CaptureRecord>[];
  }
}

/// Decodes the four legacy SharedPreferences JSON values with exactly the
/// lenient semantics the app has always used (bad items fall back inside
/// fromJson, corrupt keys decode to empty). Single source for both the legacy
/// load path and migration input.
DomainData decodeLegacyDomain({
  required String? cats,
  String? accts,
  String? ledgers,
  required String? txns,
  required String? loans,
  required String? projects,
  String? bills,
  String? goals,
  String? goalMoves,
  String? groups,
  String? qrCards,
  String? captures,
}) => DomainData(
  categories: _decodeList(cats, Category.fromJson),
  accounts: accts == null || accts.isEmpty
      ? defaultAccounts()
      : _decodeList(accts, Account.fromJson),
  ledgers: normalizeLedgers(_decodeList(ledgers, Ledger.fromJson)),
  transactions: _decodeList(txns, Txn.fromJson),
  loans: _decodeList(loans, Loan.fromJson),
  projects: _decodeList(projects, Project.fromJson),
  bills: _decodeList(bills, Bill.fromJson),
  goals: _decodeList(goals, Goal.fromJson),
  goalMoves: _decodeList(goalMoves, GoalMove.fromJson),
  groups: _decodeGroupsRaw(groups),
  qrCards: _decodeQrCardsRaw(qrCards),
  captures: _decodeCapturesRaw(captures),
);
