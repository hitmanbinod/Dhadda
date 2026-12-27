// What the actions on several selected entries did, so each can be undone.
import 'models.dart';
import 'sync/capture_sort.dart' show CaptureRecord;

/// The one field [ExpenseStore.changeEntries] changes per call.
enum EntryField { category, ledger, project }

class EntryChange {
  final EntryField field;

  /// The value the entries were given.
  final String value;

  /// Each changed entry's id and the value it had before.
  final Map<String, String> oldValues;

  const EntryChange({
    required this.field,
    required this.value,
    this.oldValues = const {},
  });

  bool get isEmpty => oldValues.isEmpty;
}

class EntryDeletion {
  final List<Txn> entries;

  /// Split loans deleted with the entries, and where they sat (ascending).
  final List<Loan> removedLoans;
  final List<int> removedIndexes;

  /// Split loans that were kept: loan id to the entry it was unlinked from.
  final Map<String, String> unlinkedLoans;

  const EntryDeletion({
    this.entries = const [],
    this.removedLoans = const [],
    this.removedIndexes = const [],
    this.unlinkedLoans = const {},
  });

  bool get isEmpty => entries.isEmpty;
}

/// An entry taken out as the owner's own money, with its records as they were.
class CapturedMove {
  final Txn entry;
  final List<CaptureRecord> records;

  const CapturedMove({required this.entry, required this.records});
}

class GroupAdd {
  final String groupId;
  final List<String> expenseIds;

  /// Entries left out, by reason.
  final int alreadyInGroup;
  final int split;
  final int income;

  const GroupAdd({
    required this.groupId,
    this.expenseIds = const [],
    this.alreadyInGroup = 0,
    this.split = 0,
    this.income = 0,
  });

  int get skipped => alreadyInGroup + split + income;
}
