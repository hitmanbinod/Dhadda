import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../store.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/sms_review_sheet.dart';
import 'capture_sort.dart';
import 'sms.dart';

/// Rows asked of the phone, so other texts cannot push bank messages out.
const _inboxLimit = 3000;

/// Above this, reading would hold up a frame or more.
const _inlineLimit = 100;

typedef _Raw = ({String id, String sender, String body, int dateMs});

List<SmsReading> _readAll((List<_Raw>, List<String>) job) => [
  for (final m in job.$1)
    readSms(
      id: m.id,
      sender: m.sender,
      body: m.body,
      dateMs: m.dateMs,
      allowedSenders: job.$2,
    ),
];

/// Sorts messages already read, against what the store holds at the time.
typedef CaptureSorter = CaptureSorted Function([Map<String, bool> answers]);

/// Reads the inbox from [sinceMs] and sorts what it finds. Messages in the
/// old imported list stay skipped.
Future<CaptureSorted> readCaptures(
  ExpenseStore store, {
  int? sinceMs,
  bool Function(SmsCandidate) trusted = isTrustedSms,
}) async => (await openCaptures(store, sinceMs: sinceMs, trusted: trusted))();

/// [readCaptures] that can sort again, after an answer, without reading the
/// inbox a second time.
Future<CaptureSorter> openCaptures(
  ExpenseStore store, {
  int? sinceMs,
  bool Function(SmsCandidate) trusted = isTrustedSms,
}) async {
  final rows = await SmsReader.readInbox(limit: _inboxLimit, since: sinceMs);
  final seen = await SmsReader.importedIds();
  final raw = <_Raw>[];
  for (final r in rows) {
    final id = '${r['id'] ?? ''}';
    final date = r['date'];
    // Without its time a message cannot be told from the next one.
    if (id.isEmpty || seen.contains(id) || date is! int) continue;
    if (sinceMs != null && date < sinceMs) continue;
    raw.add((
      id: id,
      sender: '${r['sender'] ?? ''}',
      body: '${r['body'] ?? ''}',
      dateMs: date,
    ));
  }
  final job = (raw, List<String>.of(store.smsSenders));
  final readings = raw.length > _inlineLimit
      ? await compute(_readAll, job)
      : _readAll(job);
  final messages = [
    for (var i = 0; i < raw.length; i++)
      (
        reading: readings[i],
        sender: raw[i].sender,
        body: raw[i].body,
        dateMs: raw[i].dateMs,
      ),
  ];
  return ([Map<String, bool> answers = const {}]) => sortCaptures(
    messages: messages,
    known: store.captures,
    entries: store.transactions,
    mine: store.ownAccounts,
    notMine: store.notOwnAccounts,
    trusted: trusted,
    answers: answers,
  );
}

/// The category the entry made from [row] gets.
String captureCategory(ExpenseStore store, CaptureRow row) {
  final c = row.candidate;
  if (row.isCharge && store.categories.any((x) => x.id == 'other')) {
    return 'other';
  }
  final type = c.isIncome ? 'income' : 'expense';
  for (final text in [c.merchant, c.note, c.body]) {
    if (text.isEmpty) continue;
    final rule = store.categoryRuleFor(text, type);
    if (rule != null) return rule.categoryId;
  }
  return categorizeSms(
    merchant: c.merchant,
    body: c.body,
    candidates: store.categories,
    income: c.isIncome,
  );
}

/// The entries and records for the rows picked.
({List<Txn> entries, List<CaptureRecord> records}) buildCaptured(
  ExpenseStore store,
  List<CaptureRow> picks,
) {
  final entries = <Txn>[];
  final records = <CaptureRecord>[];
  for (final row in picks) {
    final c = row.candidate;
    // Only an expense has a merchant; who sent money goes into the note.
    final note = c.isIncome && c.merchant.isNotEmpty
        ? ['From ${c.merchant}', if (c.note.isNotEmpty) c.note].join(' · ')
        : c.note;
    final entry = Txn(
      id: const Uuid().v4(),
      type: c.isIncome ? 'income' : 'expense',
      amount: c.amount,
      categoryId: captureCategory(store, row),
      date: c.date.millisecondsSinceEpoch,
      note: note,
      mode: c.mode,
      accountId: store.accountIdForModeOrDefault(c.mode),
      projectId: '',
      ledgerId: store.currentLedgerId,
      merchant: c.isIncome ? null : normalizedMerchant(c.merchant),
    );
    entries.add(entry);
    records.add(row.record.copyWith(txnId: entry.id, status: 'added'));
  }
  return (entries: entries, records: records);
}

/// The Auto path: adds what is ready and trusted from the messages that came
/// after Auto was switched on and leaves the rest for review. Moved money is
/// not saved: it is worked out again on every read, so it stays listed until a
/// review is finished and its other side can still pair. Returns the ids of
/// the entries added. Safe to run twice at once.
Future<List<String>> runAutoCapture(
  ExpenseStore store, {
  bool Function(SmsCandidate) trusted = isTrustedSms,
}) async {
  if (!store.loaded || store.smsMode != 'auto') return const [];
  // Already on Auto before the switch-on time was kept: start from now.
  if (store.smsAutoSince == 0) {
    await store.setSmsAutoSince(DateTime.now().millisecondsSinceEpoch);
  }
  // A day earlier, so a pair or a repeat that straddles the start is seen.
  final sorted = await readCaptures(
    store,
    sinceMs: store.smsAutoSince - const Duration(days: 1).inMilliseconds,
    trusted: trusted,
  );
  if (store.smsMode != 'auto') return const [];
  final since = store.smsAutoSince;
  bool fresh(DateTime date) => date.millisecondsSinceEpoch >= since;

  final ready = [
    for (final r in sorted.ready)
      if (fresh(r.candidate.date)) r,
  ];
  final picks = [
    for (final r in ready)
      if (r.trusted) r,
  ];
  final waiting = [
    for (final r in sorted.check)
      if (fresh(r.candidate.date)) r,
    for (final r in ready)
      if (!r.trusted) r,
  ];
  final built = buildCaptured(store, picks);
  final saved = await store.saveCaptured(
    entries: built.entries,
    records: built.records,
  );
  if (!saved) return const [];
  store.smsToCheck = waiting.length;
  final have = {for (final t in store.transactions) t.id};
  return [
    for (final t in built.entries)
      if (have.contains(t.id)) t.id,
  ];
}

/// Set while a scan is reading, so a second tap opens no second sheet.
bool _scanning = false;

/// Opt-in SMS import shared by Settings and the Home overflow menu. What it
/// finds is added only from the review sheet.
Future<void> scanSmsNow(BuildContext context, ExpenseStore store) async {
  if (_scanning) return;
  _scanning = true;
  final CaptureSorter sorter;
  try {
    final found = await _scan(context, store);
    if (found == null) return;
    sorter = found;
  } finally {
    _scanning = false;
  }
  if (!context.mounted) return;
  await showSmsReviewSheet(
    context,
    store: store,
    sorter: sorter,
    messenger: ScaffoldMessenger.of(context),
  );
}

/// Null when there is nothing to show.
Future<CaptureSorter?> _scan(BuildContext context, ExpenseStore store) async {
  final messenger = ScaffoldMessenger.of(context);
  final allowed = await SmsReader.ensurePermission();
  if (!context.mounted) return null;
  if (!allowed) {
    AppSnackBar.showOn(
      messenger,
      'SMS permission needed - enable it to scan texts.',
    );
    return null;
  }
  AppSnackBar.showOn(
    messenger,
    'Reading SMS…',
    duration: const Duration(seconds: 1),
  );
  final sorter = await openCaptures(store);
  final sorted = sorter();
  if (sorted.ready.isEmpty &&
      sorted.check.isEmpty &&
      sorted.moved.isEmpty &&
      sorted.leftOut.isEmpty) {
    store.smsToCheck = 0;
    AppSnackBar.showOn(messenger, 'No new bank/wallet SMS found.');
    return null;
  }
  return sorter;
}
