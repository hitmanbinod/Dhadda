// SharedPreferences backend: the exact Phase 0/1 JSON behavior, kept for
// Flutter Web (which never opens SQLite) and as the degraded fallback when
// the native database cannot be opened. One prefs key per collection, same
// keys and shapes the app has always used.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../sync/capture_sort.dart' show CaptureRecord, mergeCaptures;
import 'domain_store.dart';

class PrefsDomainStore implements DomainStore {
  static const kCats = 'expense_cats_v1';
  static const kAccts = 'expense_accounts_v1';
  static const kLedgers = 'expense_ledgers_v1';
  static const kTxns = 'expense_txns_v1';
  static const kLoans = 'expense_loans_v1';
  static const kProjects = 'expense_projects_v1';
  static const kBills = 'expense_bills_v1';
  static const kGoals = 'expense_goals_v1';
  static const kGoalMoves = 'expense_goal_moves_v1';

  /// Part 2 bill groups are nested JSON, one key for the whole collection.
  static const kGroups = 'expense_groups_v1';

  /// Part 3 QR cards: metadata only (image bytes stay in app-private files).
  static const kQrCards = 'expense_qr_cards_v1';

  /// Codes of bank messages already dealt with.
  static const kCaptures = 'expense_captures_v1';

  /// Phase 4 sync metadata (web + fallback backends). Native stores the
  /// same information in row columns / the tombstones table.
  static const kRevs = 'expense_sync_revs_v1';
  static const kTombs = 'expense_sync_tombs_v1';

  final SharedPreferences prefs;
  PrefsDomainStore(this.prefs);

  /// Writes [value] under [key], turning a refused write into a throw.
  ///
  /// `SharedPreferences.setString` reports a refused write by returning false
  /// rather than throwing -- which is what the web backend does when
  /// localStorage is full. Callers used to discard that bool, so on web a
  /// quota-exhausted save looked identical to a successful one: the store
  /// cleared its error and the UI showed "Saved" for data that was never
  /// written. Throwing here lets [_persistDomain] revert and report instead.
  Future<void> _put(String key, String value) async {
    if (!await prefs.setString(key, value)) {
      throw StateError('SharedPreferences refused the write to $key');
    }
  }

  @override
  Future<DomainData> loadDomain() async => decodeLegacyDomain(
    cats: prefs.getString(kCats),
    accts: prefs.getString(kAccts),
    ledgers: prefs.getString(kLedgers),
    txns: prefs.getString(kTxns),
    loans: prefs.getString(kLoans),
    projects: prefs.getString(kProjects),
    bills: prefs.getString(kBills),
    goals: prefs.getString(kGoals),
    goalMoves: prefs.getString(kGoalMoves),
    groups: prefs.getString(kGroups),
    qrCards: prefs.getString(kQrCards),
    captures: prefs.getString(kCaptures),
  );

  Future<void> _saveCaptures(List<CaptureRecord> records) async {
    if (records.isEmpty && !prefs.containsKey(kCaptures)) return;
    await _put(kCaptures, jsonEncode([for (final r in records) r.toJson()]));
  }

  /// Several keys, so no transaction: a refused write puts the old values
  /// back, and entries go in before the records that point at them.
  @override
  Future<void> saveCaptured({
    List<CapturedEntry> entries = const [],
    List<CaptureRecord> records = const [],
    List<TombEntry> removed = const [],
  }) async {
    final old = {
      for (final key in const [kTxns, kRevs, kTombs, kCaptures])
        key: prefs.getString(key),
    };
    try {
      for (final tomb in removed) {
        await saveTombstone(tomb);
        await deleteTransaction(tomb.id);
      }
      for (final e in entries) {
        await upsertTransaction(e.txn, rev: e.rev, by: e.by);
      }
      if (records.isNotEmpty) {
        await _saveCaptures(
          mergeCaptures([...(await loadDomain()).captures, ...records]),
        );
      }
    } catch (_) {
      for (final MapEntry(:key, :value) in old.entries) {
        if (value == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, value);
        }
      }
      rethrow;
    }
  }

  /// As [saveCaptured], a refused write puts the old values back. Each key is
  /// read and written once, however many records there are.
  @override
  Future<void> saveBatch({
    List<CapturedEntry> entries = const [],
    List<TombEntry> removed = const [],
    List<({String type, String id})> revived = const [],
    List<RevisedLoan> loans = const [],
    List<TombEntry> removedLoans = const [],
    List<RevisedRecord> meta = const [],
  }) async {
    final old = {
      for (final key in const [kTxns, kLoans, kRevs, kTombs])
        key: prefs.getString(key),
    };
    final domain = await loadDomain();
    final txns = {for (final t in domain.transactions) t.id: t};
    final lent = {for (final l in domain.loans) l.id: l};
    final revs = _readRevs();
    final tombs = {for (final t in await loadTombstones()) t.key: t};
    for (final t in removed) {
      tombs[t.key] = t;
      txns.remove(t.id);
    }
    for (final t in removedLoans) {
      tombs[t.key] = t;
      lent.remove(t.id);
    }
    for (final e in entries) {
      txns[e.txn.id] = e.txn;
      revs['txn/${e.txn.id}'] = RecordMeta(rev: e.rev, by: e.by);
    }
    for (final l in loans) {
      lent[l.loan.id] = l.loan;
      revs['loan/${l.loan.id}'] = RecordMeta(rev: l.rev, by: l.by);
    }
    for (final m in meta) {
      revs['${m.type}/${m.id}'] = RecordMeta(rev: m.rev, by: m.by);
    }
    for (final r in revived) {
      tombs.remove('${r.type}/${r.id}');
    }
    try {
      await _put(kTombs, jsonEncode([for (final t in tombs.values) t.toJson()]));
      await saveTransactions(txns.values.toList());
      await _put(kLoans, jsonEncode([for (final l in lent.values) l.toJson()]));
      await _put(
        kRevs,
        jsonEncode(revs.map((k, v) => MapEntry(k, v.toJson()))),
      );
    } catch (_) {
      for (final MapEntry(:key, :value) in old.entries) {
        if (value == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, value);
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> replaceAll(DomainData data) async {
    await _put(
      kCats,
      jsonEncode([for (final c in data.categories) c.toJson()]),
    );
    await _put(
      kAccts,
      jsonEncode([for (final a in data.accounts) a.toJson()]),
    );
    await _put(
      kLedgers,
      jsonEncode([
        for (final l in data.ledgers.isEmpty ? defaultLedgers() : data.ledgers)
          l.toJson(),
      ]),
    );
    await _put(
      kTxns,
      jsonEncode([for (final t in data.transactions) t.toJson()]),
    );
    await _put(
      kLoans,
      jsonEncode([for (final l in data.loans) l.toJson()]),
    );
    await _put(
      kProjects,
      jsonEncode([for (final p in data.projects) p.toJson()]),
    );
    await _saveBills(data.bills);
    await _saveGoals(data.goals);
    await _saveGoalMoves(data.goalMoves);
    await _put(kGroups, encodeGroups(data.groups));
    await _put(kQrCards, encodeQrCards(data.qrCards));
    await _saveCaptures(data.captures);
  }

  @override
  Future<void> saveCategories(List<Category> categories) async {
    await _put(
      kCats,
      jsonEncode([for (final c in categories) c.toJson()]),
    );
  }

  @override
  Future<void> saveAccounts(List<Account> accounts) async {
    await _put(kAccts, jsonEncode([for (final a in accounts) a.toJson()]));
  }

  @override
  Future<void> saveLedgers(List<Ledger> ledgers) async {
    await _put(
      kLedgers,
      jsonEncode([for (final l in ledgers) l.toJson()]),
    );
  }

  @override
  Future<void> saveGroups(List<Group> groups) async {
    await _put(kGroups, encodeGroups(groups));
  }

  @override
  Future<void> saveQrCards(List<QrCard> cards) async {
    await _put(kQrCards, encodeQrCards(cards));
  }

  @override
  Future<void> saveTransactions(List<Txn> transactions) async {
    await _put(
      kTxns,
      jsonEncode([for (final t in transactions) t.toJson()]),
    );
  }

  @override
  Future<void> upsertTransaction(Txn txn, {int? rev, String? by}) async {
    final current = (await loadDomain()).transactions;
    final i = current.indexWhere((t) => t.id == txn.id);
    if (i < 0) {
      current.add(txn);
    } else {
      current[i] = txn;
    }
    await saveTransactions(current);
    if (rev != null) {
      await saveRecordMeta('txn', txn.id, rev, by ?? '');
    }
  }

  @override
  Future<void> deleteTransaction(String id) async {
    final current = (await loadDomain()).transactions;
    current.removeWhere((t) => t.id == id);
    await saveTransactions(current);
  }

  @override
  Future<void> upsertLoan(Loan loan, {int? rev, String? by}) async {
    final current = (await loadDomain()).loans;
    final i = current.indexWhere((l) => l.id == loan.id);
    if (i < 0) {
      current.add(loan);
    } else {
      current[i] = loan;
    }
    await _put(
      kLoans,
      jsonEncode([for (final l in current) l.toJson()]),
    );
    if (rev != null) {
      await saveRecordMeta('loan', loan.id, rev, by ?? '');
    }
  }

  @override
  Future<void> deleteLoan(String id) async {
    final current = (await loadDomain()).loans;
    current.removeWhere((l) => l.id == id);
    await _put(
      kLoans,
      jsonEncode([for (final l in current) l.toJson()]),
    );
  }

  @override
  Future<void> upsertProject(Project project, {int? rev, String? by}) async {
    final current = (await loadDomain()).projects;
    final i = current.indexWhere((p) => p.id == project.id);
    if (i < 0) {
      current.add(project);
    } else {
      current[i] = project;
    }
    await _put(
      kProjects,
      jsonEncode([for (final p in current) p.toJson()]),
    );
    if (rev != null) {
      await saveRecordMeta('proj', project.id, rev, by ?? '');
    }
  }

  @override
  Future<void> deleteProject(String id) async {
    final current = (await loadDomain()).projects;
    current.removeWhere((p) => p.id == id);
    await _put(
      kProjects,
      jsonEncode([for (final p in current) p.toJson()]),
    );
  }

  Future<void> _saveBills(List<Bill> bills) =>
      _put(kBills, jsonEncode([for (final b in bills) b.toJson()]));

  @override
  Future<void> upsertBill(Bill bill, {int? rev, String? by}) async {
    final current = (await loadDomain()).bills;
    final i = current.indexWhere((b) => b.id == bill.id);
    if (i < 0) {
      current.add(bill);
    } else {
      current[i] = bill;
    }
    await _saveBills(current);
    if (rev != null) {
      await saveRecordMeta('bill', bill.id, rev, by ?? '');
    }
  }

  @override
  Future<void> deleteBill(String id) async {
    final current = (await loadDomain()).bills;
    current.removeWhere((b) => b.id == id);
    await _saveBills(current);
  }

  Future<void> _saveGoals(List<Goal> goals) =>
      _put(kGoals, jsonEncode([for (final g in goals) g.toJson()]));

  Future<void> _saveGoalMoves(List<GoalMove> moves) =>
      _put(kGoalMoves, jsonEncode([for (final m in moves) m.toJson()]));

  @override
  Future<void> upsertGoal(Goal goal, {int? rev, String? by}) async {
    final current = (await loadDomain()).goals;
    final i = current.indexWhere((g) => g.id == goal.id);
    if (i < 0) {
      current.add(goal);
    } else {
      current[i] = goal;
    }
    await _saveGoals(current);
    if (rev != null) {
      await saveRecordMeta('goal', goal.id, rev, by ?? '');
    }
  }

  @override
  Future<void> deleteGoal(String id) async {
    final current = (await loadDomain()).goals;
    current.removeWhere((g) => g.id == id);
    await _saveGoals(current);
  }

  @override
  Future<void> upsertGoalMove(GoalMove move, {int? rev, String? by}) async {
    final current = (await loadDomain()).goalMoves;
    final i = current.indexWhere((m) => m.id == move.id);
    if (i < 0) {
      current.add(move);
    } else {
      current[i] = move;
    }
    await _saveGoalMoves(current);
    if (rev != null) {
      await saveRecordMeta('goalmove', move.id, rev, by ?? '');
    }
  }

  @override
  Future<void> deleteGoalMove(String id) async {
    final current = (await loadDomain()).goalMoves;
    current.removeWhere((m) => m.id == id);
    await _saveGoalMoves(current);
  }

  @override
  Future<Map<String, int>> counts() async {
    final d = await loadDomain();
    return {
      'categories': d.categories.length,
      'transactions': d.transactions.length,
      'loans': d.loans.length,
      'projects': d.projects.length,
    };
  }

  @override
  Future<void> close() async {}

  Map<String, RecordMeta> _readRevs() {
    try {
      final raw = prefs.getString(kRevs);
      if (raw == null || raw.isEmpty) return {};
      final m = jsonDecode(raw);
      if (m is! Map<String, dynamic>) return {};
      final out = <String, RecordMeta>{};
      m.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          try {
            out[k] = RecordMeta.fromJson(v);
          } catch (_) {}
        }
      });
      return out;
    } catch (_) {
      return {};
    }
  }

  @override
  Future<Map<String, RecordMeta>> loadRecordMeta() async => _readRevs();

  @override
  Future<void> saveRecordMeta(
    String type,
    String id,
    int rev,
    String by,
  ) async {
    final map = _readRevs();
    map['$type/$id'] = RecordMeta(rev: rev, by: by);
    await _put(
      kRevs,
      jsonEncode(map.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  @override
  Future<List<TombEntry>> loadTombstones() async {
    try {
      final raw = prefs.getString(kTombs);
      if (raw == null || raw.isEmpty) return [];
      final v = jsonDecode(raw);
      if (v is! List) return [];
      return [
        for (final e in v)
          if (TombEntry.tryParse(e) != null) TombEntry.tryParse(e)!,
      ];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> saveTombstone(TombEntry tomb) async {
    final current = await loadTombstones();
    final i = current.indexWhere((t) => t.type == tomb.type && t.id == tomb.id);
    if (i < 0) {
      current.add(tomb);
    } else {
      current[i] = tomb;
    }
    await _put(
      kTombs,
      jsonEncode([for (final t in current) t.toJson()]),
    );
  }

  @override
  Future<void> deleteTombstone(String type, String id) async {
    final current = await loadTombstones();
    current.removeWhere((t) => t.type == type && t.id == id);
    await _put(
      kTombs,
      jsonEncode([for (final t in current) t.toJson()]),
    );
  }

  @override
  Future<void> resetSyncMeta() async {
    await prefs.remove(kRevs);
    await prefs.remove(kTombs);
  }

  @override
  Future<void> applyV2({
    required DomainData data,
    required Map<String, RecordMeta> meta,
    required List<TombEntry> tombs,
  }) async {
    // Groups and QR cards are phone-local: v2 sync never carries them, so
    // keep the rows already on this device instead of clearing them.
    final local = await loadDomain();
    final localGroups = local.groups;
    await replaceAll(
     DomainData(
       categories: data.categories,
       accounts: data.accounts,
       ledgers: data.ledgers,
       transactions: data.transactions,
       loans: data.loans,
       projects: data.projects,
       bills: data.bills,
       goals: data.goals,
       goalMoves: data.goalMoves,
       groups: localGroups,
      qrCards: local.qrCards,
      captures: local.captures,
     ),
    );
    await _put(
      kRevs,
      jsonEncode(meta.map((k, v) => MapEntry(k, v.toJson()))),
    );
    await _put(
      kTombs,
      jsonEncode([for (final t in tombs) t.toJson()]),
    );
  }
}
