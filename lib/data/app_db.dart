// Drift/SQLite schema for Dhadda domain data (Phase 2).
//
// Tables mirror lib/models.dart 1:1 — same fields, same semantics, same IDs.
// Money stays REAL (Dart double round-trips bit-exact; see docs/PERSISTENCE.md).
// Category list order is preserved via an explicit sort_order column.
// Schema version 1 was the Phase 2 baseline; version 2 (Phase 4) added the
// per-record rev/rev_by columns and the tombstones table. The upgrade step is
// written to be resumable — see [_ensureColumns] and onUpgrade below.
import 'package:drift/drift.dart';

import '../models.dart';

part 'app_db.g.dart';

/// Round 3: user-made payment accounts. No balance is stored here.
@DataClassName('AccountRow')
class Accounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => text()();
  IntColumn get color => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get archived => integer().withDefault(const Constant(0))();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

/// "Accounts" in the UI: whose books an entry belongs to. Distinct from the
/// Round 3 payment-method [Accounts] table. Built-in ids are deterministic.
@DataClassName('LedgerRow')
class Ledgers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get isDefault => integer().withDefault(const Constant(0))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  IntColumn get icon => integer().withDefault(const Constant(0))();

  /// 'icon' or 'emoji'; old rows default to 'icon'.
  TextColumn get iconType =>
      text().withDefault(const Constant(kAccountIconTypeIcon))();

  /// Named icon key or a single emoji; old rows are backfilled in v6.
  TextColumn get iconValue => text().withDefault(const Constant(''))();
  TextColumn get budgets => text().withDefault(const Constant(''))();

  /// What the book may spend in a month; 0 = no limit.
  RealColumn get monthlyLimit => real().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Round 3: receipt photos are files on this phone; only their metadata is
/// indexed here. Never included in sync or JSON backups.
@DataClassName('ReceiptRow')
class Receipts extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text()();
  TextColumn get fileName => text()();
  IntColumn get addedAt => integer()();
  IntColumn get width => integer().withDefault(const Constant(0))();
  IntColumn get height => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get icon => integer()();
  IntColumn get color => integer()();
  RealColumn get budget => real()();
  IntColumn get sortOrder => integer()();
  /// expense | income. Old rows default to expense.
  TextColumn get type => text().withDefault(const Constant('expense'))();
  // Phase 4 sync metadata: per-record logical revision + author device.
  // Defaults keep pre-v2 rows valid (rev 0 = unknown history baseline).
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TxnRow')
// Justified by actual queries: monthTxns() filters date on every Home
// build, spendByCategory() filters categoryId, projectTxns() projectId.
@TableIndex(name: 'idx_transactions_date', columns: {#date})
@TableIndex(name: 'idx_transactions_category', columns: {#categoryId})
@TableIndex(name: 'idx_transactions_project', columns: {#projectId})
@TableIndex(name: 'idx_transactions_account', columns: {#accountId})
@TableIndex(name: 'idx_transactions_ledger', columns: {#ledgerId})
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();
  RealColumn get amount => real()();
  TextColumn get categoryId => text().references(Categories, #id)();
  // Nullable during migration: old rows are backfilled to a deterministic id.
  TextColumn get accountId => text().nullable()();
  IntColumn get date => integer()();
  TextColumn get note => text()();
  TextColumn get mode => text()();
  TextColumn get projectId => text()();
  // Phase 5 ledgers: old rows receive the Personal id during the v4 upgrade.
  TextColumn get ledgerId =>
      text().withDefault(const Constant(kPersonalLedgerId))();
  /// Optional merchant name on an expense; old rows stay NULL.
  TextColumn get merchant => text().nullable()();
  /// The bill and due date this entry paid; NULL for ordinary entries.
  TextColumn get billId => text().nullable()();
  TextColumn get billDue => text().nullable()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ProjectRow')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get note => text()();
  IntColumn get created => integer()();
  IntColumn get icon => integer()();
  IntColumn get color => integer()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('LoanRow')
@TableIndex(name: 'idx_loans_ledger', columns: {#ledgerId})
class Loans extends Table {
  TextColumn get id => text()();
  TextColumn get person => text()();
  TextColumn get kind => text()();
  RealColumn get principal => real()();
  IntColumn get dateLent => integer()();
  IntColumn get dueDate => integer().nullable()();
  TextColumn get note => text()();
  IntColumn get remindAt => integer()();
  TextColumn get ledgerId =>
      text().withDefault(const Constant(kPersonalLedgerId))();
  TextColumn get splitOf => text().nullable()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TopupRow')
class LoanTopups extends Table {
  TextColumn get id => text()();
  TextColumn get loanId =>
      text().references(Loans, #id, onDelete: KeyAction.cascade)();
  RealColumn get amount => real()();
  IntColumn get date => integer()();
  TextColumn get note => text()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RepaymentRow')
class LoanRepayments extends Table {
  TextColumn get id => text()();
  TextColumn get loanId =>
      text().references(Loans, #id, onDelete: KeyAction.cascade)();
  RealColumn get amount => real()();
  IntColumn get date => integer()();
  TextColumn get note => text()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Part 2 local bill groups. Phone-only: no sync revisions and no link to
/// expense/loan tables, so group money never changes Home/History/Insights.
@DataClassName('GroupRow')
class Groups extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  TextColumn get kind => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupMemberRow')
class GroupMembers extends Table {
  TextColumn get id => text()();
  TextColumn get groupId =>
      text().references(Groups, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupExpenseRow')
class GroupExpenses extends Table {
  TextColumn get id => text()();
  TextColumn get groupId =>
      text().references(Groups, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  RealColumn get totalAmount => real()();
  TextColumn get paidByMemberId => text()();
  TextColumn get splitMethod => text()();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  TextColumn get categoryId => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupShareRow')
class GroupExpenseShares extends Table {
  TextColumn get id => text()();
  TextColumn get expenseId =>
      text().references(GroupExpenses, #id, onDelete: KeyAction.cascade)();
  TextColumn get memberId => text()();
  RealColumn get shareAmount => real()();
  IntColumn get weight => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GroupSettlementRow')
class GroupSettlements extends Table {
  TextColumn get id => text()();
  TextColumn get groupId =>
      text().references(Groups, #id, onDelete: KeyAction.cascade)();
  TextColumn get fromMemberId => text()();
  TextColumn get toMemberId => text()();
  RealColumn get amount => real()();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  TextColumn get note => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Part 3 QR cards. Phone-local: no sync revisions and no link to expense or
/// group tables. The image itself is an app-private file; only its path lives
/// in this row and in backups.
@DataClassName('QrCardRow')
class QrCards extends Table {
  TextColumn get id => text()();
  TextColumn get label => text()();
  TextColumn get holder => text()();
  TextColumn get maskedRef => text().withDefault(const Constant(''))();
  TextColumn get imagePath => text().withDefault(const Constant(''))();
  IntColumn get isPinned => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Expected payments. Paid state is derived from transactions.bill_id.
@DataClassName('BillRow')
class Bills extends Table {
  TextColumn get id => text()();
  TextColumn get ledgerId =>
      text().withDefault(const Constant(kPersonalLedgerId))();
  TextColumn get name => text()();
  RealColumn get amount => real()();
  TextColumn get categoryId => text()();
  TextColumn get mode => text()();
  TextColumn get accountId => text().withDefault(const Constant(''))();
  TextColumn get repeat => text()();
  TextColumn get cal => text()();
  TextColumn get anchor => text()();
  IntColumn get remindDays => integer().withDefault(const Constant(1))();
  IntColumn get remindMinute =>
      integer().withDefault(const Constant(kBillDefaultRemindMinute))();
  IntColumn get active => integer().withDefault(const Constant(1))();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();

  /// JSON list of skipped due dates.
  TextColumn get skips => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// "Every N weeks / months".
  IntColumn get every => integer().withDefault(const Constant(1))();

  /// AD 'yyyy-mm-dd'; NULL = no end date.
  TextColumn get endDate => text().nullable()();

  /// Ends after this many cycles; NULL = no limit.
  IntColumn get endCount => integer().nullable()();

  /// The bill's own icon key or emoji; '' = its category's icon.
  TextColumn get iconType => text().withDefault(const Constant(''))();
  TextColumn get iconValue => text().withDefault(const Constant(''))();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Savings goals. What is saved is derived from [GoalMoves].
@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get ledgerId =>
      text().withDefault(const Constant(kPersonalLedgerId))();
  TextColumn get name => text()();
  TextColumn get iconType =>
      text().withDefault(const Constant(kAccountIconTypeIcon))();
  TextColumn get iconValue => text().withDefault(const Constant(''))();
  IntColumn get color => integer().withDefault(const Constant(0))();
  RealColumn get target => real()();

  /// AD 'yyyy-mm-dd'; NULL = no date.
  TextColumn get targetDate => text().nullable()();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  IntColumn get archived => integer().withDefault(const Constant(0))();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Money in (positive) or out (negative) of a goal. No foreign key: a sync
/// merge decides which moves still have a goal.
@DataClassName('GoalMoveRow')
class GoalMoves extends Table {
  TextColumn get id => text()();
  TextColumn get goalId => text()();
  RealColumn get amount => real()();
  IntColumn get date => integer()();
  TextColumn get note => text().withDefault(const Constant(''))();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  TextColumn get revBy => text().withDefault(const Constant(''))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Phase 4 deletion records. Never garbage-collected in Phase 4: a tombstone
/// must outlive every peer that might still hold the deleted record.
@DataClassName('TombstoneRow')
class Tombstones extends Table {
  TextColumn get type => text()();
  TextColumn get recordId => text()();
  IntColumn get rev => integer()();
  TextColumn get revBy => text()();
  @override
  Set<Column> get primaryKey => {type, recordId};
}

/// Bank messages already dealt with, as codes and never their text.
/// Phone-local: no sync revisions.
@DataClassName('CaptureDbRow')
class Captures extends Table {
  TextColumn get id => text()();
  TextColumn get textKey => text()();
  TextColumn get refKey => text().withDefault(const Constant(''))();
  RealColumn get amount => real()();
  IntColumn get isIncome => integer()();
  IntColumn get date => integer()();
  TextColumn get txnId => text().withDefault(const Constant(''))();
  TextColumn get status => text()();
  @override
  Set<Column> get primaryKey => {id};
}

/// Tables that exist in the database right now, lowercased as SQLite
/// stores them.
Future<Set<String>> _existingTables(Migrator m) async {
  final rows = await m.database
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  return rows.map((r) => r.read<String>('name').toLowerCase()).toSet();
}

/// Adds [columns] to [table], skipping any that are already present.
///
/// Drift writes `user_version` only after onUpgrade returns, so an upgrade
/// interrupted part-way (process killed, crash, battery pull) leaves the
/// database still claiming the old version with half of the new columns
/// applied. A bare `addColumn` would then throw "duplicate column name" on
/// every launch and drift caches that error, leaving the file permanently
/// unreadable. Checking first makes the step idempotent, so the retry simply
/// finishes whatever the interrupted run had not applied yet.
Future<void> _ensureColumns(
  Migrator m,
  TableInfo<Table, Object?> table,
  List<GeneratedColumn> columns,
) async {
  final info = await m.database
      .customSelect('PRAGMA table_info(${table.actualTableName})')
      .get();
  final present = info.map((r) => r.read<String>('name').toLowerCase()).toSet();
  for (final column in columns) {
    if (present.contains(column.name.toLowerCase())) continue;
    await m.addColumn(table, column);
  }
}

@DriftDatabase(
  tables: [
    Accounts,
    Ledgers,
    Receipts,
    Categories,
    Transactions,
    Projects,
    Loans,
    LoanTopups,
    LoanRepayments,
    Groups,
    GroupMembers,
    GroupExpenses,
    GroupExpenseShares,
    GroupSettlements,
    QrCards,
    Bills,
    Goals,
    GoalMoves,
    Tombstones,
    Captures,
  ],
)
class AppDb extends _$AppDb {
  AppDb(super.executor);

  /// Single source for the schema version (used by the database and by
  /// privacy-safe diagnostics alike). v4 adds ledgers ("Accounts"); v5 adds
  /// their icon and per-account budgets; v6 adds the named `iconType` /
  /// `iconValue` pair while keeping the legacy code point intact; v7 adds the
  /// optional `merchant` column on transactions; v8 adds the category
  /// `type` column so expense and income sets stay separate; v9 adds the five
  /// local bill-group tables; v10 adds the phone-local QR cards table (no
  /// existing table or column is changed); v11 adds an expense's category,
  /// a share's count and a payment's note; v12 adds a group's type; v13 adds
  /// the nullable `splitOf` link on loans; v14 adds the bills table and the
  /// nullable `billId` / `billDue` pair on transactions; v15 adds the richer
  /// bill columns, a book's monthly limit and the goals and goal-moves tables;
  /// v16 adds a bill's own icon. All have defaults or are nullable. v17 adds
  /// the phone-local captures table (no existing table or column is changed).
  static const dbSchemaVersion = 17;

  @override
  int get schemaVersion => dbSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // NOT NULL WITH DEFAULT: pre-v2 rows stay valid (rev 0 baseline).
        // Every step is guarded so an interrupted upgrade resumes instead of
        // failing forever — see [_ensureColumns].
        await _ensureColumns(m, categories, [categories.rev, categories.revBy]);
        await _ensureColumns(m, transactions, [
          transactions.rev,
          transactions.revBy,
        ]);
        await _ensureColumns(m, projects, [projects.rev, projects.revBy]);
        await _ensureColumns(m, loans, [loans.rev, loans.revBy]);
        await _ensureColumns(m, loanTopups, [loanTopups.rev, loanTopups.revBy]);
        await _ensureColumns(m, loanRepayments, [
          loanRepayments.rev,
          loanRepayments.revBy,
        ]);
        if (!(await _existingTables(m)).contains('tombstones')) {
          await m.createTable(tombstones);
        }
        // @TableIndex entries only build in onCreate; upgraded databases
        // need them explicitly (IF NOT EXISTS for idempotence).
        for (final stmt in [
          'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions (date)',
          'CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions (category_id)',
          'CREATE INDEX IF NOT EXISTS idx_transactions_project ON transactions (project_id)',
        ]) {
          await m.database.customStatement(stmt);
        }
      }
      if (from < 3) {
        // Round 3 accounts + receipts. Every step is guarded so an
        // interrupted upgrade resumes instead of failing forever.
        final tables = await _existingTables(m);
        if (!tables.contains('accounts')) await m.createTable(accounts);
        if (!tables.contains('receipts')) await m.createTable(receipts);
        await _ensureColumns(m, transactions, [transactions.accountId]);
        await m.database.customStatement(
          'CREATE INDEX IF NOT EXISTS idx_transactions_account '
          'ON transactions (account_id)',
        );
        await m.database.customStatement(
          'CREATE INDEX IF NOT EXISTS idx_receipts_entry '
          'ON receipts (entry_id)',
        );
        // Deterministic defaults: identical on every device, so independent
        // migrations converge and sync never creates duplicates.
        for (final a in defaultAccounts()) {
          await m.database.customStatement(
            "INSERT OR IGNORE INTO accounts "
            "(id, name, type, color, sort_order, archived, rev, rev_by) "
            "VALUES ('${a.id}', '${a.name}', '${a.type}', ${a.color}, "
            "${a.sortOrder}, 0, 0, '')",
          );
        }
        // Backfill only NULL account ids; never touch an existing choice or
        // the legacy mode value.
        await m.database.customStatement(
          "UPDATE transactions SET account_id = "
          "CASE mode WHEN 'bank' THEN 'acct_bank' "
          "WHEN 'card' THEN 'acct_card' "
          "WHEN 'ewallet' THEN 'acct_ewallet' ELSE 'acct_cash' END "
          "WHERE account_id IS NULL",
        );
      }
      if (from < 4) {
        // Ledgers ("Accounts"). Every step is guarded so an interrupted
        // upgrade resumes instead of failing forever (see [_ensureColumns]).
        final tables = await _existingTables(m);
        if (!tables.contains('ledgers')) await m.createTable(ledgers);
        await _ensureColumns(m, transactions, [transactions.ledgerId]);
        await _ensureColumns(m, loans, [loans.ledgerId]);
        for (final stmt in [
          'CREATE INDEX IF NOT EXISTS idx_transactions_ledger '
              'ON transactions (ledger_id)',
          'CREATE INDEX IF NOT EXISTS idx_loans_ledger ON loans (ledger_id)',
        ]) {
          await m.database.customStatement(stmt);
        }
        // Deterministic seeds: both devices derive the same ids, and a
        // custom ledger added by the user is never overwritten.
        for (final l in defaultLedgers()) {
          await m.database.customStatement(
            "INSERT OR IGNORE INTO ledgers "
            "(id, name, is_default, sort_order, created_at, rev, rev_by) "
            "VALUES ('${l.id}', '${l.name}', ${l.isDefault ? 1 : 0}, "
            "${l.sortOrder}, ${l.createdAt}, 0, '')",
          );
        }
        // Old rows get the Personal id via the column default; the explicit
        // pass also repairs a partially applied (interrupted) upgrade.
        // Non-empty choices are left alone — never drop or rewrite data.
        for (final table in ['transactions', 'loans']) {
          await m.database.customStatement(
            "UPDATE $table SET ledger_id = '$kPersonalLedgerId' "
            "WHERE ledger_id IS NULL OR ledger_id = ''",
          );
        }
      }
      if (from < 5) {
        // Per-account icon and budgets. Guarded so an interrupted upgrade
        // resumes; the Dart migration copies legacy category budgets once.
        await _ensureColumns(m, ledgers, [ledgers.icon, ledgers.budgets]);
        for (final l in defaultLedgers()) {
          await m.database.customStatement(
            "UPDATE ledgers SET icon = ${l.icon} "
            "WHERE id = '${l.id}' AND icon = 0",
          );
        }
      }
      if (from < 6) {
        // Named icon fields. Both columns have defaults (NOT NULL), so old
        // rows stay valid even if this step is interrupted and resumed.
        await _ensureColumns(m, ledgers, [ledgers.iconType, ledgers.iconValue]);
        for (final l in defaultLedgers()) {
          await m.database.customStatement(
            "UPDATE ledgers SET icon_type = '${l.iconType}', "
            "icon_value = '${l.iconValue}' WHERE id = '${l.id}'",
          );
        }
        // Custom books keep their old Material code point verbatim through
        // the `code:<n>` form; the Dart migration resolves it for display.
        await m.database.customStatement(
          "UPDATE ledgers SET icon_value = 'code:' || icon "
          "WHERE icon_value = '' AND icon <> 0 AND id NOT IN "
          "('$kPersonalLedgerId', '$kBusinessLedgerId')",
        );
        await m.database.customStatement(
          "UPDATE ledgers SET icon_value = 'wallet' "
          "WHERE icon_value = '' AND icon = 0 AND id NOT IN "
          "('$kPersonalLedgerId', '$kBusinessLedgerId')",
        );
      }
      if (from < 7) {
        // Optional merchant name. NULLable, so old rows stay valid even if
        // an interrupted upgrade is resumed (see [_ensureColumns]).
        await _ensureColumns(m, transactions, [transactions.merchant]);
      }
      if (from < 8) {
        // Old categories are expenses; the default keeps existing rows valid.
        await _ensureColumns(m, categories, [categories.type]);
      }
      if (from < 9) {
        // Bill groups are additive and phone-local. Parent tables first;
        // every create is guarded so an interrupted upgrade resumes without
        // failing on "table already exists". Nothing existing is dropped.
        final tables = await _existingTables(m);
        final newTables = <TableInfo<Table, Object?>>[
          groups,
          groupMembers,
          groupExpenses,
          groupExpenseShares,
          groupSettlements,
        ];
        for (final table in newTables) {
          if (!tables.contains(table.actualTableName)) {
            await m.createTable(table);
          }
        }
      }
      if (from < 10) {
        // QR cards are additive and phone-local. The guarded create makes an
        // interrupted upgrade resumable; nothing existing is dropped.
        final tables = await _existingTables(m);
        if (!tables.contains(qrCards.actualTableName)) {
          await m.createTable(qrCards);
        }
      }
      if (from < 11) {
        // Group expense category, share count and payment note. Defaults
        // keep every existing row valid.
        await _ensureColumns(m, groupExpenses, [groupExpenses.categoryId]);
        await _ensureColumns(m, groupExpenseShares, [
          groupExpenseShares.weight,
        ]);
        await _ensureColumns(m, groupSettlements, [groupSettlements.note]);
      }
      if (from < 12) {
        await _ensureColumns(m, groups, [groups.kind]);
      }
      if (from < 13) {
        // Nullable link from a split loan to its transaction; old rows
        // read null. Guarded so an interrupted upgrade resumes.
        await _ensureColumns(m, loans, [loans.splitOf]);
      }
      if (from < 14) {
        // Bills are additive. Guarded so an interrupted upgrade resumes. No
        // earlier step creates `transactions`, so the columns cannot collide.
        if (!(await _existingTables(m)).contains(bills.actualTableName)) {
          await m.createTable(bills);
        }
        await _ensureColumns(m, transactions, [
          transactions.billId,
          transactions.billDue,
        ]);
      }
      if (from < 15) {
        // Additive. The v14 step above creates `bills` with these columns
        // already, so each one is added only when missing.
        await _ensureColumns(m, bills, [
          bills.note,
          bills.every,
          bills.endDate,
          bills.endCount,
        ]);
        await _ensureColumns(m, ledgers, [ledgers.monthlyLimit]);
        final tables = await _existingTables(m);
        if (!tables.contains(goals.actualTableName)) {
          await m.createTable(goals);
        }
        if (!tables.contains(goalMoves.actualTableName)) {
          await m.createTable(goalMoves);
        }
      }
      if (from < 16) {
        // Additive. A `bills` table created by the v14 step above already has
        // these columns, so each one is added only when missing.
        await _ensureColumns(m, bills, [bills.iconType, bills.iconValue]);
      }
      if (from < 17) {
        // Additive. Guarded so an interrupted upgrade resumes.
        if (!(await _existingTables(m)).contains(captures.actualTableName)) {
          await m.createTable(captures);
        }
      }
    },
  );
}
