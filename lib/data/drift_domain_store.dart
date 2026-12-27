// SQLite backend via Drift, used on Android/desktop. Web never constructs
// this (see db_connection.dart): it imports only drift core + the
// conditional connection, never the sqlite3 native binding.
//
// Sync revisions travel in the same row write as the data (atomic); bulk
// wholesale writes preserve each row's existing revision unless the caller
// passes explicit metadata (used by merge application).
import 'dart:convert';

import 'package:drift/drift.dart';

import '../models.dart';
import '../sync/sync_v2.dart' show SyncType;
import 'app_db.dart';
import 'db_recovery.dart';
import 'db_connection.dart';
import 'domain_store.dart';

/// Raw SQL table names (verified against generated $name values).
const _tables = {
  SyncType.cat: 'categories',
  SyncType.acct: 'accounts',
  SyncType.ledger: 'ledgers',
  SyncType.txn: 'transactions',
  SyncType.proj: 'projects',
  SyncType.loan: 'loans',
  SyncType.topup: 'loan_topups',
  SyncType.repay: 'loan_repayments',
  SyncType.bill: 'bills',
  SyncType.goal: 'goals',
  SyncType.goalMove: 'goal_moves',
};

class DriftDomainStore implements DomainStore {
  final AppDb db;
  DriftDomainStore(this.db);

  /// Opens the app-private database file. Throws when SQLite is unavailable;
  /// callers fall back to the prefs backend and retry later.
  static Future<DriftDomainStore> open() async {
    // Safety copies before any schema upgrade; both are one-time and best
    // effort. The migration itself is inside a single Drift transaction.
    await backupDatabaseBeforeMigration();
    await backupDatabaseBeforeLedgerMigration();
    return DriftDomainStore(AppDb(openDbConnection()));
  }

  Future<T> _tx<T>(Future<T> Function() work) => db.transaction(work);

  /// Rewrites the file, so deleted rows do not linger in it.
  Future<void> compact() => db.customStatement('VACUUM');

  Future<RecordMeta> _rowMeta(String table, String id) async {
    final row = await db
        .customSelect(
          'SELECT rev, rev_by AS by FROM "$table" WHERE id = ?',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    if (row == null) return const RecordMeta(rev: 0, by: '');
    return RecordMeta(rev: row.read<int>('rev'), by: row.read<String>('by'));
  }

  // ---------- mapping (model <-> row, field for field) ----------

  CategoriesCompanion _catCompanion(
    Category c,
    int order,
    int rev,
    String by,
  ) => CategoriesCompanion(
    id: Value(c.id),
    name: Value(c.name),
    icon: Value(c.icon),
    color: Value(c.color),
    budget: Value(c.budget),
    sortOrder: Value(order),
    type: Value(c.type == 'income' ? 'income' : 'expense'),
    rev: Value(rev),
    revBy: Value(by),
  );

  Category _toCategory(CategoryRow r) => Category(
    id: r.id,
    name: r.name,
    icon: r.icon,
    color: r.color,
    budget: r.budget,
    type: r.type == 'income' ? 'income' : 'expense',
  );

  Account _toAccount(AccountRow r) => Account(
    id: r.id,
    name: r.name,
    type: r.type,
    color: r.color,
    sortOrder: r.sortOrder,
    archived: r.archived != 0,
  );

  AccountsCompanion _accountCompanion(
    Account a,
    int order,
    int rev,
    String by,
  ) => AccountsCompanion(
    id: Value(a.id),
    name: Value(a.name),
    type: Value(a.type),
    color: Value(a.color),
    sortOrder: Value(order),
    archived: Value(a.archived ? 1 : 0),
    rev: Value(rev),
    revBy: Value(by),
  );

  Ledger _toLedger(LedgerRow r) {
    var budgets = <String, double>{};
    if (r.budgets.isNotEmpty) {
      try {
        budgets = Ledger.fromJson({'budgets': jsonDecode(r.budgets)}).budgets;
      } catch (_) {}
    }
    return Ledger(
      id: r.id,
      name: r.name,
      isDefault: r.isDefault != 0,
      sortOrder: r.sortOrder,
      createdAt: r.createdAt,
      icon: r.icon,
      iconType: r.iconType,
      iconValue: r.iconValue,
      budgets: budgets,
      monthlyLimit: r.monthlyLimit,
    );
  }

  LedgersCompanion _ledgerCompanion(Ledger l, int order, int rev, String by) =>
      LedgersCompanion(
        id: Value(l.id),
        name: Value(l.name),
        isDefault: Value(l.isDefault ? 1 : 0),
        sortOrder: Value(order),
        createdAt: Value(l.createdAt),
        rev: Value(rev),
        revBy: Value(by),
        icon: Value(l.icon),
        iconType: Value(l.iconType),
        iconValue: Value(l.effectiveIconValue),
        budgets: Value(l.budgets.isEmpty ? '' : jsonEncode(l.budgets)),
        monthlyLimit: Value(l.monthlyLimit),
      );

  TransactionsCompanion _txnCompanion(Txn t, int rev, String by) =>
      TransactionsCompanion(
        id: Value(t.id),
        type: Value(t.type),
        amount: Value(t.amount),
        categoryId: Value(t.categoryId),
        accountId: Value(t.accountId.isEmpty ? null : t.accountId),
        date: Value(t.date),
        note: Value(t.note),
        mode: Value(t.mode),
        projectId: Value(t.projectId),
        ledgerId: Value(t.ledgerId),
        merchant: Value(t.merchant),
        billId: Value(t.billId),
        billDue: Value(t.billDue),
        rev: Value(rev),
        revBy: Value(by),
      );

  Txn _toTxn(TxnRow r) => Txn(
    id: r.id,
    type: r.type,
    amount: r.amount,
    categoryId: r.categoryId,
    accountId: r.accountId ?? '',
    date: r.date,
    note: r.note,
    mode: r.mode,
    projectId: r.projectId,
    ledgerId: ledgerIdFromJson(r.ledgerId),
    merchant: normalizedMerchant(r.merchant),
    billId: optionalId(r.billId),
    billDue: optionalId(r.billDue),
  );

  BillsCompanion _billCompanion(Bill b, int rev, String by) => BillsCompanion(
    id: Value(b.id),
    ledgerId: Value(b.ledgerId),
    name: Value(b.name),
    amount: Value(b.amount),
    categoryId: Value(b.categoryId),
    mode: Value(b.mode),
    accountId: Value(b.accountId),
    repeat: Value(b.repeat),
    cal: Value(b.cal),
    anchor: Value(b.anchor),
    remindDays: Value(b.remindDays),
    remindMinute: Value(b.remindMinute),
    active: Value(b.active ? 1 : 0),
    createdAt: Value(b.createdAt),
    skips: Value(b.skips.isEmpty ? '' : jsonEncode(b.skips)),
    note: Value(b.note),
    every: Value(b.every),
    endDate: Value(b.endDate),
    endCount: Value(b.endCount),
    iconType: Value(b.iconType),
    iconValue: Value(b.iconValue),
    rev: Value(rev),
    revBy: Value(by),
  );

  GoalsCompanion _goalCompanion(Goal g, int rev, String by) => GoalsCompanion(
    id: Value(g.id),
    ledgerId: Value(g.ledgerId),
    name: Value(g.name),
    iconType: Value(g.iconType),
    iconValue: Value(g.iconValue),
    color: Value(g.color),
    target: Value(g.target),
    targetDate: Value(g.targetDate),
    createdAt: Value(g.createdAt),
    archived: Value(g.archived ? 1 : 0),
    rev: Value(rev),
    revBy: Value(by),
  );

  Goal _toGoal(GoalRow r) => Goal.fromJson({
    'id': r.id,
    'ledgerId': r.ledgerId,
    'name': r.name,
    'iconType': r.iconType,
    'iconValue': r.iconValue,
    'color': r.color,
    'target': r.target,
    'targetDate': r.targetDate,
    'createdAt': r.createdAt,
    'archived': r.archived != 0,
  });

  GoalMovesCompanion _moveCompanion(GoalMove m, int rev, String by) =>
      GoalMovesCompanion(
        id: Value(m.id),
        goalId: Value(m.goalId),
        amount: Value(m.amount),
        date: Value(m.date),
        note: Value(m.note),
        rev: Value(rev),
        revBy: Value(by),
      );

  GoalMove _toGoalMove(GoalMoveRow r) => GoalMove(
    id: r.id,
    goalId: r.goalId,
    amount: r.amount,
    date: r.date,
    note: r.note,
  );

  Object? _jsonOrNull(String raw) {
    if (raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  Bill _toBill(BillRow r) {
    final skips = _jsonOrNull(r.skips);
    // Through fromJson so a hand-edited row gets the same leniency.
    return Bill.fromJson({
      'id': r.id,
      'ledgerId': r.ledgerId,
      'name': r.name,
      'amount': r.amount,
      'categoryId': r.categoryId,
      'mode': r.mode,
      'accountId': r.accountId,
      'repeat': r.repeat,
      'cal': r.cal,
      'anchor': r.anchor,
      'remindDays': r.remindDays,
      'remindMinute': r.remindMinute,
      'active': r.active != 0,
      'createdAt': r.createdAt,
      'skips': skips,
      'note': r.note,
      'every': r.every,
      'endDate': r.endDate,
      'endCount': r.endCount,
      'iconType': r.iconType,
      'iconValue': r.iconValue,
    });
  }

  ProjectsCompanion _projectCompanion(Project p, int rev, String by) =>
      ProjectsCompanion(
        id: Value(p.id),
        name: Value(p.name),
        note: Value(p.note),
        created: Value(p.created),
        icon: Value(p.icon),
        color: Value(p.color),
        rev: Value(rev),
        revBy: Value(by),
      );

  Project _toProject(ProjectRow r) => Project(
    id: r.id,
    name: r.name,
    note: r.note,
    created: r.created,
    icon: r.icon,
    color: r.color,
  );

  LoansCompanion _loanCompanion(Loan l, int rev, String by) => LoansCompanion(
    id: Value(l.id),
    person: Value(l.person),
    kind: Value(l.kind),
    principal: Value(l.lent),
    dateLent: Value(l.dateLent),
    dueDate: Value(l.dueDate),
    note: Value(l.note),
    remindAt: Value(l.remindAt),
    ledgerId: Value(l.ledgerId),
    splitOf: Value(l.splitOf),
    rev: Value(rev),
    revBy: Value(by),
  );

  Future<void> _writeLoanChildren(
    Loan l,
    Future<RecordMeta> Function(String type, String id) metaOf,
  ) async {
    await (db.delete(db.loanTopups)..where((t) => t.loanId.equals(l.id))).go();
    await (db.delete(
      db.loanRepayments,
    )..where((t) => t.loanId.equals(l.id))).go();
    for (final t in l.topups) {
      final m = await metaOf(SyncType.topup, t.id);
      await db
          .into(db.loanTopups)
          .insert(
            LoanTopupsCompanion(
              id: Value(t.id),
              loanId: Value(l.id),
              amount: Value(t.amount),
              date: Value(t.date),
              note: Value(t.note),
              rev: Value(m.rev),
              revBy: Value(m.by),
            ),
          );
    }
    for (final r in l.repayments) {
      final m = await metaOf(SyncType.repay, r.id);
      await db
          .into(db.loanRepayments)
          .insert(
            LoanRepaymentsCompanion(
              id: Value(r.id),
              loanId: Value(l.id),
              amount: Value(r.amount),
              date: Value(r.date),
              note: Value(r.note),
              rev: Value(m.rev),
              revBy: Value(m.by),
            ),
          );
    }
  }

  Future<Loan> _toLoan(
    LoanRow l,
    List<Topup> topups,
    List<Repayment> repayments,
  ) async => Loan(
    id: l.id,
    person: l.person,
    kind: l.kind,
    lent: l.principal,
    dateLent: l.dateLent,
    dueDate: l.dueDate,
    note: l.note,
    remindAt: l.remindAt,
    ledgerId: ledgerIdFromJson(l.ledgerId),
    splitOf: l.splitOf,
    topups: topups,
    repayments: repayments,
  );

  Future<List<Loan>> _readLoans() async {
    final rows = await db.select(db.loans).get();
    final topups = await db.select(db.loanTopups).get();
    final repayments = await db.select(db.loanRepayments).get();
    final out = <Loan>[];
    for (final l in rows) {
      out.add(
        await _toLoan(
          l,
          [
            for (final t in topups.where((t) => t.loanId == l.id))
              Topup(id: t.id, amount: t.amount, date: t.date, note: t.note),
          ],
          [
            for (final r in repayments.where((r) => r.loanId == l.id))
              Repayment(id: r.id, amount: r.amount, date: r.date, note: r.note),
          ],
        ),
      );
    }
    return out;
  }

  Future<Map<String, RecordMeta>> _currentMeta() => loadRecordMeta();

  // ---------- phone-local bill groups ----------

  /// Every group holds the same "You" member id, but `group_members.id` is
  /// unique across the table, so that one row is stored per group.
  static String _memberRowId(String groupId, String memberId) =>
      memberId == kYouMemberId ? '$kYouMemberId@$groupId' : memberId;

  static String _memberId(String rowId) =>
      rowId.startsWith('$kYouMemberId@') ? kYouMemberId : rowId;

  Group _toGroup(
    GroupRow g,
    List<GroupMemberRow> members,
    List<GroupExpenseRow> expenses,
    List<GroupShareRow> shares,
    List<GroupSettlementRow> settlements,
  ) => Group(
    id: g.id,
    name: g.name,
    createdAt: g.createdAt,
    kind: g.kind,
    members: [
      for (final m in members)
        if (m.groupId == g.id) GroupMember(id: _memberId(m.id), name: m.name),
    ],
    expenses: [
      for (final e in expenses)
        if (e.groupId == g.id)
          GroupExpense(
            id: e.id,
            title: e.title,
            total: e.totalAmount,
            paidByMemberId: e.paidByMemberId,
            splitMethod: e.splitMethod,
            createdAt: e.createdAt,
            categoryId: e.categoryId,
            shares: [
              for (final s in shares)
                if (s.expenseId == e.id)
                  GroupShare(
                    id: s.id,
                    memberId: s.memberId,
                    amount: s.shareAmount,
                    weight: s.weight,
                  ),
            ],
          ),
    ],
    settlements: [
      for (final s in settlements)
        if (s.groupId == g.id)
          GroupSettlement(
            id: s.id,
            fromMemberId: s.fromMemberId,
            toMemberId: s.toMemberId,
            amount: s.amount,
            createdAt: s.createdAt,
            note: s.note,
          ),
    ],
  );

  Future<List<Group>> _readGroups() async {
    final rows = await db.select(db.groups).get();
    final members = await db.select(db.groupMembers).get();
    final expenses = await db.select(db.groupExpenses).get();
    final shares = await db.select(db.groupExpenseShares).get();
    final settlements = await db.select(db.groupSettlements).get();
    return [
      for (final g in rows)
        _toGroup(g, members, expenses, shares, settlements),
    ];
  }

  /// Child-first delete, parent-first insert; called inside the same
  /// transaction as the rest of a wholesale write.
  Future<void> _writeGroups(List<Group> groups) async {
    await db.delete(db.groupExpenseShares).go();
    await db.delete(db.groupSettlements).go();
    await db.delete(db.groupExpenses).go();
    await db.delete(db.groupMembers).go();
    await db.delete(db.groups).go();
    for (final g in groups) {
      await db
          .into(db.groups)
          .insert(
            GroupsCompanion(
              id: Value(g.id),
              name: Value(g.name),
              createdAt: Value(g.createdAt),
              kind: Value(g.kind),
            ),
          );
      for (final m in g.members) {
        await db
            .into(db.groupMembers)
            .insert(
              GroupMembersCompanion(
                id: Value(_memberRowId(g.id, m.id)),
                groupId: Value(g.id),
                name: Value(m.name),
              ),
            );
      }
      for (final e in g.expenses) {
        await db
            .into(db.groupExpenses)
            .insert(
              GroupExpensesCompanion(
                id: Value(e.id),
                groupId: Value(g.id),
                title: Value(e.title),
                totalAmount: Value(e.total),
                paidByMemberId: Value(e.paidByMemberId),
                splitMethod: Value(e.splitMethod),
                createdAt: Value(e.createdAt),
                categoryId: Value(e.categoryId),
              ),
            );
        for (final s in e.shares) {
          await db
              .into(db.groupExpenseShares)
              .insert(
                GroupExpenseSharesCompanion(
                  id: Value(s.id),
                  expenseId: Value(e.id),
                  memberId: Value(s.memberId),
                  shareAmount: Value(s.amount),
                  weight: Value(s.weight),
                ),
              );
        }
      }
      for (final s in g.settlements) {
        await db
            .into(db.groupSettlements)
            .insert(
              GroupSettlementsCompanion(
                id: Value(s.id),
                groupId: Value(g.id),
                fromMemberId: Value(s.fromMemberId),
                toMemberId: Value(s.toMemberId),
                amount: Value(s.amount),
                createdAt: Value(s.createdAt),
                note: Value(s.note),
              ),
            );
      }
    }
  }

  // ---------- phone-local QR cards ----------

  Future<List<QrCard>> _readQrCards() async {
    final rows = await db.select(db.qrCards).get();
    return [
      for (final r in rows)
        QrCard(
          id: r.id,
          label: r.label,
          holder: r.holder,
          maskedRef: r.maskedRef,
          imagePath: r.imagePath,
          isPinned: r.isPinned == 1,
          createdAt: r.createdAt,
        ),
    ];
  }

  Future<void> _writeQrCards(List<QrCard> cards) async {
    await db.delete(db.qrCards).go();
    for (final c in cards) {
      await db.into(db.qrCards).insert(
            QrCardsCompanion(
              id: Value(c.id),
              label: Value(c.label),
              holder: Value(c.holder),
              maskedRef: Value(c.maskedRef),
              imagePath: Value(c.imagePath),
              isPinned: Value(c.isPinned ? 1 : 0),
              createdAt: Value(c.createdAt),
            ),
          );
    }
  }

  // ---------- phone-local message records ----------

  Future<List<CaptureRecord>> _readCaptures() async => [
    for (final r in await db.select(db.captures).get())
      CaptureRecord(
        id: r.id,
        textKey: r.textKey,
        refKey: r.refKey,
        amount: r.amount,
        isIncome: r.isIncome == 1,
        date: r.date,
        txnId: r.txnId,
        status: r.status,
      ),
  ];

  Future<void> _putCapture(CaptureRecord r) => db
      .into(db.captures)
      .insertOnConflictUpdate(
        CapturesCompanion(
          id: Value(r.id),
          textKey: Value(r.textKey),
          refKey: Value(r.refKey),
          amount: Value(r.amount),
          isIncome: Value(r.isIncome ? 1 : 0),
          date: Value(r.date),
          txnId: Value(r.txnId),
          status: Value(r.status),
        ),
      );

  @override
  Future<void> saveCaptured({
    List<CapturedEntry> entries = const [],
    List<CaptureRecord> records = const [],
    List<TombEntry> removed = const [],
  }) => _tx(() async {
    for (final tomb in removed) {
      await saveTombstone(tomb);
      await deleteTransaction(tomb.id);
    }
    for (final e in entries) {
      await upsertTransaction(e.txn, rev: e.rev, by: e.by);
    }
    for (final r in records) {
      await _putCapture(r);
    }
  });

  @override
  Future<void> saveBatch({
    List<CapturedEntry> entries = const [],
    List<TombEntry> removed = const [],
    List<({String type, String id})> revived = const [],
    List<RevisedLoan> loans = const [],
    List<TombEntry> removedLoans = const [],
    List<RevisedRecord> meta = const [],
  }) => _tx(() async {
    for (final tomb in removed) {
      await saveTombstone(tomb);
      await deleteTransaction(tomb.id);
    }
    for (final tomb in removedLoans) {
      await saveTombstone(tomb);
      await deleteLoan(tomb.id);
    }
    for (final e in entries) {
      await upsertTransaction(e.txn, rev: e.rev, by: e.by);
    }
    for (final l in loans) {
      await upsertLoan(l.loan, rev: l.rev, by: l.by);
    }
    for (final m in meta) {
      await saveRecordMeta(m.type, m.id, m.rev, m.by);
    }
    for (final r in revived) {
      await deleteTombstone(r.type, r.id);
    }
  });

  // ---------- DomainStore ----------

  @override
  Future<DomainData> loadDomain() async {
    final cats = await (db.select(
      db.categories,
    )..orderBy([(c) => OrderingTerm.asc(c.sortOrder)])).get();
    final accts = await (db.select(
      db.accounts,
    )..orderBy([(a) => OrderingTerm.asc(a.sortOrder)])).get();
    final ledgers = await (db.select(
      db.ledgers,
    )..orderBy([(l) => OrderingTerm.asc(l.sortOrder)])).get();
    final txns = await db.select(db.transactions).get();
    final projects = await db.select(db.projects).get();
    final loans = await _readLoans();
    final bills = await db.select(db.bills).get();
    final goals = await db.select(db.goals).get();
    final goalMoves = await db.select(db.goalMoves).get();
    final groups = await _readGroups();
    final qrCards = await _readQrCards();
    return DomainData(
      categories: [for (final r in cats) _toCategory(r)],
      accounts: [for (final r in accts) _toAccount(r)],
      ledgers: normalizeLedgers([for (final r in ledgers) _toLedger(r)]),
      transactions: [for (final r in txns) _toTxn(r)],
      loans: loans,
      projects: [for (final r in projects) _toProject(r)],
      bills: [for (final r in bills) _toBill(r)],
      goals: [for (final r in goals) _toGoal(r)],
      goalMoves: [for (final r in goalMoves) _toGoalMove(r)],
      groups: groups,
      qrCards: qrCards,
      captures: await _readCaptures(),
    );
  }

  @override
  Future<void> replaceAll(DomainData data) => _tx(() async {
    // Child-first deletes, parent-first inserts: safe under FK checks.
    // Revisions are preserved per id (fresh databases start at 0).
    final meta = await _currentMeta();
    RecordMeta at(String type, String id) =>
        meta['$type/$id'] ?? const RecordMeta(rev: 0, by: '');
    await db.delete(db.loanRepayments).go();
    await db.delete(db.loanTopups).go();
    await db.delete(db.transactions).go();
    await db.delete(db.loans).go();
    await db.delete(db.projects).go();
    await db.delete(db.bills).go();
    await db.delete(db.goalMoves).go();
    await db.delete(db.goals).go();
    await db.delete(db.categories).go();
    await db.delete(db.accounts).go();
    await db.delete(db.ledgers).go();
    for (var i = 0; i < data.categories.length; i++) {
      final c = data.categories[i];
      final m = at(SyncType.cat, c.id);
      await db.into(db.categories).insert(_catCompanion(c, i, m.rev, m.by));
    }
    for (var i = 0; i < data.accounts.length; i++) {
      final a = data.accounts[i];
      final m = at(SyncType.acct, a.id);
      await db.into(db.accounts).insert(_accountCompanion(a, i, m.rev, m.by));
    }
    final ledgers = normalizeLedgers(
      data.ledgers.isEmpty ? defaultLedgers() : data.ledgers,
    );
    for (var i = 0; i < ledgers.length; i++) {
      final l = ledgers[i];
      final m = at(SyncType.ledger, l.id);
      await db.into(db.ledgers).insert(_ledgerCompanion(l, i, m.rev, m.by));
    }
    for (final p in data.projects) {
      final m = at(SyncType.proj, p.id);
      await db.into(db.projects).insert(_projectCompanion(p, m.rev, m.by));
    }
    for (final l in data.loans) {
      final m = at(SyncType.loan, l.id);
      await db.into(db.loans).insert(_loanCompanion(l, m.rev, m.by));
      await _writeLoanChildren(l, (t, id) async => at(t, id));
    }
    for (final t in data.transactions) {
      final m = at(SyncType.txn, t.id);
      await db.into(db.transactions).insert(_txnCompanion(t, m.rev, m.by));
    }
    for (final b in data.bills) {
      final m = at(SyncType.bill, b.id);
      await db.into(db.bills).insert(_billCompanion(b, m.rev, m.by));
    }
    for (final g in data.goals) {
      final m = at(SyncType.goal, g.id);
      await db.into(db.goals).insert(_goalCompanion(g, m.rev, m.by));
    }
    for (final move in data.goalMoves) {
      final m = at(SyncType.goalMove, move.id);
      await db.into(db.goalMoves).insert(_moveCompanion(move, m.rev, m.by));
    }
    await _writeGroups(data.groups);
    await _writeQrCards(data.qrCards);
    await db.delete(db.captures).go();
    for (final r in data.captures) {
      await _putCapture(r);
    }
  });

  @override
  Future<void> saveGroups(List<Group> groups) => _tx(() async {
    await _writeGroups(groups);
  });

  @override
  Future<void> saveQrCards(List<QrCard> cards) => _tx(() async {
    await _writeQrCards(cards);
  });

  @override
  Future<void> saveCategories(List<Category> categories) => _tx(() async {
    final meta = await _currentMeta();
    await db.delete(db.categories).go();
    for (var i = 0; i < categories.length; i++) {
      final c = categories[i];
      final m =
          meta['${SyncType.cat}/${c.id}'] ?? const RecordMeta(rev: 0, by: '');
      await db.into(db.categories).insert(_catCompanion(c, i, m.rev, m.by));
    }
  });

  @override
  Future<void> saveAccounts(List<Account> accounts) => _tx(() async {
    final meta = await _currentMeta();
    await db.delete(db.accounts).go();
    for (var i = 0; i < accounts.length; i++) {
      final a = accounts[i];
      final m =
          meta['${SyncType.acct}/${a.id}'] ?? const RecordMeta(rev: 0, by: '');
      await db.into(db.accounts).insert(_accountCompanion(a, i, m.rev, m.by));
    }
  });

  @override
  Future<void> saveLedgers(List<Ledger> ledgers) => _tx(() async {
    final meta = await _currentMeta();
    await db.delete(db.ledgers).go();
    final rows = normalizeLedgers(ledgers);
    for (var i = 0; i < rows.length; i++) {
      final l = rows[i];
      final m =
          meta['${SyncType.ledger}/${l.id}'] ??
          const RecordMeta(rev: 0, by: '');
      await db.into(db.ledgers).insert(_ledgerCompanion(l, i, m.rev, m.by));
    }
  });

  @override
  Future<void> saveTransactions(List<Txn> transactions) => _tx(() async {
    final meta = await _currentMeta();
    await db.delete(db.transactions).go();
    for (final t in transactions) {
      final m =
          meta['${SyncType.txn}/${t.id}'] ?? const RecordMeta(rev: 0, by: '');
      await db.into(db.transactions).insert(_txnCompanion(t, m.rev, m.by));
    }
  });

  @override
  Future<void> upsertTransaction(Txn txn, {int? rev, String? by}) =>
      _tx(() async {
        final m = (rev == null)
            ? await _rowMeta(_tables[SyncType.txn]!, txn.id)
            : RecordMeta(rev: rev, by: by ?? '');
        await db
            .into(db.transactions)
            .insertOnConflictUpdate(_txnCompanion(txn, m.rev, m.by));
      });

  @override
  Future<void> deleteTransaction(String id) => _tx(() async {
    await (db.delete(db.transactions)..where((t) => t.id.equals(id))).go();
  });

  @override
  Future<void> upsertLoan(Loan loan, {int? rev, String? by}) => _tx(() async {
    final m = (rev == null)
        ? await _rowMeta(_tables[SyncType.loan]!, loan.id)
        : RecordMeta(rev: rev, by: by ?? '');
    await db
        .into(db.loans)
        .insertOnConflictUpdate(_loanCompanion(loan, m.rev, m.by));
    final meta = await _currentMeta();
    await _writeLoanChildren(
      loan,
      (t, id) async => meta['$t/$id'] ?? const RecordMeta(rev: 0, by: ''),
    );
  });

  @override
  Future<void> deleteLoan(String id) => _tx(() async {
    // Children cascade, but delete explicitly first for clarity.
    await (db.delete(db.loanTopups)..where((t) => t.loanId.equals(id))).go();
    await (db.delete(
      db.loanRepayments,
    )..where((t) => t.loanId.equals(id))).go();
    await (db.delete(db.loans)..where((t) => t.id.equals(id))).go();
  });

  @override
  Future<void> upsertProject(Project project, {int? rev, String? by}) =>
      _tx(() async {
        final m = (rev == null)
            ? await _rowMeta(_tables[SyncType.proj]!, project.id)
            : RecordMeta(rev: rev, by: by ?? '');
        await db
            .into(db.projects)
            .insertOnConflictUpdate(_projectCompanion(project, m.rev, m.by));
      });

  @override
  Future<void> deleteProject(String id) => _tx(() async {
    await (db.delete(db.projects)..where((t) => t.id.equals(id))).go();
  });

  @override
  Future<void> upsertBill(Bill bill, {int? rev, String? by}) => _tx(() async {
    final m = (rev == null)
        ? await _rowMeta(_tables[SyncType.bill]!, bill.id)
        : RecordMeta(rev: rev, by: by ?? '');
    await db
        .into(db.bills)
        .insertOnConflictUpdate(_billCompanion(bill, m.rev, m.by));
  });

  @override
  Future<void> deleteBill(String id) => _tx(() async {
    await (db.delete(db.bills)..where((t) => t.id.equals(id))).go();
  });

  @override
  Future<void> upsertGoal(Goal goal, {int? rev, String? by}) => _tx(() async {
    final m = (rev == null)
        ? await _rowMeta(_tables[SyncType.goal]!, goal.id)
        : RecordMeta(rev: rev, by: by ?? '');
    await db
        .into(db.goals)
        .insertOnConflictUpdate(_goalCompanion(goal, m.rev, m.by));
  });

  @override
  Future<void> deleteGoal(String id) => _tx(() async {
    await (db.delete(db.goals)..where((t) => t.id.equals(id))).go();
  });

  @override
  Future<void> upsertGoalMove(GoalMove move, {int? rev, String? by}) =>
      _tx(() async {
        final m = (rev == null)
            ? await _rowMeta(_tables[SyncType.goalMove]!, move.id)
            : RecordMeta(rev: rev, by: by ?? '');
        await db
            .into(db.goalMoves)
            .insertOnConflictUpdate(_moveCompanion(move, m.rev, m.by));
      });

  @override
  Future<void> deleteGoalMove(String id) => _tx(() async {
    await (db.delete(db.goalMoves)..where((t) => t.id.equals(id))).go();
  });

  @override
  Future<Map<String, int>> counts() async {
    final cats = await db.managers.categories.count();
    final txns = await db.managers.transactions.count();
    final loans = await db.managers.loans.count();
    final projects = await db.managers.projects.count();
    return {
      'categories': cats,
      'transactions': txns,
      'loans': loans,
      'projects': projects,
    };
  }

  @override
  Future<void> close() => db.close();

  // ---------- sync metadata (revisions + tombstones) ----------

  @override
  Future<Map<String, RecordMeta>> loadRecordMeta() async {
    final out = <String, RecordMeta>{};
    Future<void> read(String table, String prefix) async {
      final rows = await db
          .customSelect('SELECT id, rev, rev_by AS by FROM "$table"')
          .get();
      for (final r in rows) {
        out['$prefix/${r.read<String>('id')}'] = RecordMeta(
          rev: r.read<int>('rev'),
          by: r.read<String>('by'),
        );
      }
    }

    await read('categories', SyncType.cat);
    await read('ledgers', SyncType.ledger);
    await read('transactions', SyncType.txn);
    await read('projects', SyncType.proj);
    await read('loans', SyncType.loan);
    await read('loan_topups', SyncType.topup);
    await read('loan_repayments', SyncType.repay);
    await read('bills', SyncType.bill);
    await read('goals', SyncType.goal);
    await read('goal_moves', SyncType.goalMove);
    return out;
  }

  @override
  Future<void> saveRecordMeta(
    String type,
    String id,
    int rev,
    String by,
  ) async {
    final table = _tables[type];
    if (table == null) return;
    await db.customStatement(
      'UPDATE "$table" SET rev = ?, rev_by = ? WHERE id = ?',
      [rev, by, id],
    );
  }

  @override
  Future<List<TombEntry>> loadTombstones() async {
    final rows = await db.select(db.tombstones).get();
    return [
      for (final r in rows)
        TombEntry(type: r.type, id: r.recordId, rev: r.rev, by: r.revBy),
    ];
  }

  @override
  Future<void> saveTombstone(TombEntry tomb) => _tx(() async {
    await db
        .into(db.tombstones)
        .insertOnConflictUpdate(
          TombstonesCompanion(
            type: Value(tomb.type),
            recordId: Value(tomb.id),
            rev: Value(tomb.rev),
            revBy: Value(tomb.by),
          ),
        );
  });

  @override
  Future<void> deleteTombstone(String type, String id) => _tx(() async {
    await (db.delete(
      db.tombstones,
    )..where((t) => t.type.equals(type) & t.recordId.equals(id))).go();
  });

  @override
  Future<void> resetSyncMeta() => _tx(() async {
    await db.delete(db.tombstones).go();
    for (final stmt in [
      'UPDATE categories SET rev = 0, rev_by = \'\'',
      'UPDATE accounts SET rev = 0, rev_by = \'\'',
      'UPDATE ledgers SET rev = 0, rev_by = \'\'',
      'UPDATE transactions SET rev = 0, rev_by = \'\'',
      'UPDATE projects SET rev = 0, rev_by = \'\'',
      'UPDATE loans SET rev = 0, rev_by = \'\'',
      'UPDATE loan_topups SET rev = 0, rev_by = \'\'',
      'UPDATE loan_repayments SET rev = 0, rev_by = \'\'',
      'UPDATE bills SET rev = 0, rev_by = \'\'',
      'UPDATE goals SET rev = 0, rev_by = \'\'',
      'UPDATE goal_moves SET rev = 0, rev_by = \'\'',
    ]) {
      await db.customStatement(stmt);
    }
  });

  @override
  Future<void> applyV2({
    required DomainData data,
    required Map<String, RecordMeta> meta,
    required List<TombEntry> tombs,
  }) => _tx(() async {
    RecordMeta at(String type, String id) =>
        meta['$type/$id'] ?? const RecordMeta(rev: 0, by: '');
    await db.delete(db.tombstones).go();
    await db.delete(db.loanRepayments).go();
    await db.delete(db.loanTopups).go();
    await db.delete(db.transactions).go();
    await db.delete(db.loans).go();
    await db.delete(db.projects).go();
    await db.delete(db.bills).go();
    await db.delete(db.goalMoves).go();
    await db.delete(db.goals).go();
    await db.delete(db.categories).go();
    await db.delete(db.accounts).go();
    await db.delete(db.ledgers).go();
    for (var i = 0; i < data.categories.length; i++) {
      final c = data.categories[i];
      final m = at(SyncType.cat, c.id);
      await db.into(db.categories).insert(_catCompanion(c, i, m.rev, m.by));
    }
    for (var i = 0; i < data.accounts.length; i++) {
      final a = data.accounts[i];
      final m = at(SyncType.acct, a.id);
      await db.into(db.accounts).insert(_accountCompanion(a, i, m.rev, m.by));
    }
    final ledgers = normalizeLedgers(
      data.ledgers.isEmpty ? defaultLedgers() : data.ledgers,
    );
    for (var i = 0; i < ledgers.length; i++) {
      final l = ledgers[i];
      final m = at(SyncType.ledger, l.id);
      await db.into(db.ledgers).insert(_ledgerCompanion(l, i, m.rev, m.by));
    }
    for (final p in data.projects) {
      final m = at(SyncType.proj, p.id);
      await db.into(db.projects).insert(_projectCompanion(p, m.rev, m.by));
    }
    for (final l in data.loans) {
      final m = at(SyncType.loan, l.id);
      await db.into(db.loans).insert(_loanCompanion(l, m.rev, m.by));
      await _writeLoanChildren(l, (t, id) async => at(t, id));
    }
    for (final t in data.transactions) {
      final m = at(SyncType.txn, t.id);
      await db.into(db.transactions).insert(_txnCompanion(t, m.rev, m.by));
    }
    for (final b in data.bills) {
      final m = at(SyncType.bill, b.id);
      await db.into(db.bills).insert(_billCompanion(b, m.rev, m.by));
    }
    for (final g in data.goals) {
      final m = at(SyncType.goal, g.id);
      await db.into(db.goals).insert(_goalCompanion(g, m.rev, m.by));
    }
    for (final move in data.goalMoves) {
      final m = at(SyncType.goalMove, move.id);
      await db.into(db.goalMoves).insert(_moveCompanion(move, m.rev, m.by));
    }
    for (final tomb in tombs) {
      await db
          .into(db.tombstones)
          .insert(
            TombstonesCompanion(
              type: Value(tomb.type),
              recordId: Value(tomb.id),
              rev: Value(tomb.rev),
              revBy: Value(tomb.by),
            ),
          );
    }
  });
}
