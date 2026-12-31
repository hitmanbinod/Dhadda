import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/sms_review_sheet.dart';
import 'capture_sort.dart';
import 'sms_scan.dart';
import 'statement_read.dart';

/// "Import statement": pick a file, read it, and look it over in the sheet SMS
/// uses. Nothing is added by itself, and no SMS access is needed.

/// The picked file's bytes, or null when none was picked. Bytes past the limit
/// are not read. Replaced in tests.
@visibleForTesting
Future<Uint8List?> Function() pickStatement = _pick;

Future<Uint8List?> _pick() async {
  // Any type: some phones grey out .xls behind a list of extensions, and the
  // content decides anyway.
  final file = await FilePicker.pickFile(type: FileType.any);
  if (file == null) return null;
  try {
    // One byte over is enough to be refused, without loading the whole file.
    if (await file.length() > statementMaxBytes) {
      return Uint8List(statementMaxBytes + 1);
    }
    return await file.readAsBytes();
  } finally {
    // The picker's own copy holds the whole statement.
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (_) {}
  }
}

typedef _Ask = ({Uint8List bytes, String currency, bool? dayFirst});

StatementResult _parse(_Ask ask) =>
    readStatement(ask.bytes, currency: ask.currency, dayFirst: ask.dayFirst);

/// A large file is read away from the screen's thread.
Future<StatementResult> _read(
  Uint8List bytes,
  String currency, [
  bool? dayFirst,
]) async {
  final ask = (bytes: bytes, currency: currency, dayFirst: dayFirst);
  return bytes.length > 100 * 1024 ? compute(_parse, ask) : _parse(ask);
}

String statementRefusal(StatementRefused refused, String currency) =>
    switch (refused.problem) {
      StatementProblem.notAStatement =>
        'That file isn’t a statement Dhadda can read.',
      StatementProblem.missingColumn =>
        'Dhadda can’t find the date or amount columns in that file.',
      StatementProblem.otherCurrency =>
        'That statement is in ${refused.currency}, and Dhadda is set to '
            '$currency.',
      StatementProblem.unreadable =>
        'Some rows couldn’t be read, so nothing was added.',
    };

/// Sorts a statement's rows against what the store holds at the time.
CaptureSorter statementSorter(ExpenseStore store, StatementRows file) => ([
  Map<String, bool?> answers = const {},
  // A file always says which way the money went.
  Map<String, bool?> ways = const {},
]) {
  var messages = file.messages;
  var there = 0;
  if (file.kind == StatementKind.dhadda) {
    // An entry with the same time, type, amount and note is that row, however
    // it got here. Each entry answers for one row.
    final have = <(int, bool, int, String), int>{};
    for (final t in store.transactions) {
      final key = (
        t.date,
        t.type == 'income',
        (t.amount * 100).round(),
        t.note,
      );
      have[key] = (have[key] ?? 0) + 1;
    }
    final fresh = <StatementMessage>[];
    for (final m in messages) {
      final c = m.reading.candidate!;
      final key = (m.dateMs, c.isIncome, (c.amount * 100).round(), c.note);
      final count = have[key] ?? 0;
      if (count > 0) {
        have[key] = count - 1;
        there++;
      } else {
        fresh.add(m);
      }
    }
    messages = fresh;
  }
  final sorted = sortCaptures(
    messages: messages,
    known: store.captures,
    entries: store.transactions,
    mine: store.ownAccounts,
    notMine: store.notOwnAccounts,
    answers: answers,
    file: true,
  );
  return CaptureSorted(
    ready: sorted.ready,
    check: sorted.check,
    moved: sorted.moved,
    leftOut: sorted.leftOut,
    skipped: sorted.skipped,
    already: sorted.already + there,
  );
};

ReviewSource _source(StatementKind kind) => ReviewSource(
  switch (kind) {
    StatementKind.esewa => 'eSewa',
    StatementKind.dhadda => 'Dhadda’s CSV',
    StatementKind.csv => 'a CSV file',
  },
  icon: AppIcons.statement,
  file: true,
);

/// Set while a file is picked and read, so a second tap does nothing.
bool _busy = false;

Future<void> importStatement(BuildContext context, ExpenseStore store) async {
  if (_busy) return;
  _busy = true;
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) => AppSnackBar.showOn(messenger, message);
  final currency = store.currency;

  StatementRows rows;
  DateQuestion? dates;
  final CaptureSorter sorter;
  try {
    final bytes = await pickStatement();
    if (bytes == null) return;
    var read = await _read(bytes, currency);
    if (read is StatementAskDate) {
      final asked = read;
      // Both readings now, so the answer needs no second wait.
      final first = await _read(bytes, currency, true);
      final second = await _read(bytes, currency, false);
      if (first is! StatementRows || second is! StatementRows) {
        final refused = first is StatementRefused ? first : second;
        say(statementRefusal(refused as StatementRefused, currency));
        return;
      }
      read = first;
      dates = DateQuestion(
        sample: asked.sample,
        dayFirst: asked.dayFirst,
        monthFirst: asked.monthFirst,
        sorter: (dayFirst) =>
            statementSorter(store, dayFirst ? first : second),
      );
    }
    if (read is StatementRefused) {
      say(statementRefusal(read, currency));
      return;
    }
    rows = read as StatementRows;
    resetCategoryGuesses(store);
    sorter = statementSorter(store, rows);
  } catch (e) {
    debugPrint('Statement import failed: ${e.runtimeType}');
    say(
      statementRefusal(
        const StatementRefused(StatementProblem.notAStatement),
        currency,
      ),
    );
    return;
  } finally {
    _busy = false;
  }
  final sorted = sorter();
  if (dates == null &&
      sorted.already > 0 &&
      sorted.ready.isEmpty &&
      sorted.check.isEmpty &&
      sorted.moved.isEmpty &&
      sorted.skipped.isEmpty) {
    say('Everything in that file is already added.');
    return;
  }
  if (!context.mounted) return;
  await showSmsReviewSheet(
    context,
    store: store,
    sorter: sorter,
    messenger: messenger,
    source: _source(rows.kind),
    dates: dates,
  );
}
