import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/sms_consent_sheet.dart';
import '../widgets/sms_review_sheet.dart';
import 'app_notice.dart';
import 'capture_sort.dart';
import 'category_guess.dart';
import 'pay_apps.dart';
import 'sms.dart';

/// Rows asked of the phone, so other texts cannot push bank messages out.
const _inboxLimit = 3000;

typedef _Raw = ({String id, String sender, String body, int dateMs});

/// How long one go of reading may hold the screen.
const _sliceMicros = 6000;

/// Readings kept between scans, so a second one reads only what is new.
final _read = <(String, int), ({String sender, String body, SmsReading was})>{};
String _readFor = '';

/// One message that breaks the reader must never keep the others from being
/// read. Null when it did; only the error's kind is printed, never content.
SmsReading? _safely(SmsReading Function() read) {
  try {
    return read();
  } catch (e) {
    debugPrint('A message could not be read: ${e.runtimeType}');
    return null;
  }
}

Future<List<SmsReading>> _readAll(ExpenseStore store, List<_Raw> raw) async {
  final allowed = List<String>.of(store.smsSenders);
  if (_readFor != allowed.join('\n')) {
    _read.clear();
    _readFor = allowed.join('\n');
  }
  final status = {for (final r in store.captures) r.id: r.status};

  // Left out by the owner can still be added, so it is read again.
  bool open(String? was) => was == 'held' || was == 'skipped';

  /// Already dealt with, and no charge of its can still be added.
  bool done(_Raw m) {
    if (status.isEmpty) return false;
    final id = captureId(m.sender, m.body, m.dateMs);
    final was = status[id];
    return was != null && !open(was) && !open(status[chargeId(id)]);
  }

  final out = <SmsReading>[];
  final slice = Stopwatch()..start();
  for (final m in raw) {
    if (slice.elapsedMicroseconds >= _sliceMicros) {
      await Future<void>.delayed(Duration.zero);
      slice.reset();
    }
    final kept = _read[(m.id, m.dateMs)];
    if (kept != null && kept.sender == m.sender && kept.body == m.body) {
      out.add(kept.was);
    } else if (done(m)) {
      out.add(const SmsReading());
    } else {
      final was =
          _safely(
            () => readSms(
              id: m.id,
              sender: m.sender,
              body: m.body,
              dateMs: m.dateMs,
              allowedSenders: allowed,
            ),
          ) ??
          const SmsReading();
      _read[(m.id, m.dateMs)] = (sender: m.sender, body: m.body, was: was);
      out.add(was);
    }
  }
  return out;
}

/// Sorts messages already read, against what the store holds at the time.
typedef CaptureSorter = CaptureSorted Function([
  Map<String, bool?> answers,
  Map<String, bool?> ways,
]);

/// Reads the inbox from [sinceMs] and sorts what it finds. Messages in the
/// old imported list stay skipped.
Future<CaptureSorted> readCaptures(
  ExpenseStore store, {
  int? sinceMs,
  bool Function(SmsCandidate) trusted = isTrustedSms,
  bool sms = true,
  List<AppNotice> notices = const [],
}) async => (await openCaptures(
  store,
  sinceMs: sinceMs,
  trusted: trusted,
  sms: sms,
  notices: notices,
))();

/// [readCaptures] that can sort again, after an answer, without reading the
/// inbox a second time. [sms] false leaves the inbox alone; [notices] are the
/// payment apps' notifications kept by the phone.
Future<CaptureSorter> openCaptures(
  ExpenseStore store, {
  int? sinceMs,
  bool Function(SmsCandidate) trusted = isTrustedSms,
  bool sms = true,
  List<AppNotice> notices = const [],
}) async {
  // Entries and rules may have changed since the last scan.
  resetCategoryGuesses(store);
  final watch = Stopwatch()..start();
  final rows = sms
      ? await SmsReader.readInbox(limit: _inboxLimit, since: sinceMs)
      : const <Map<String, dynamic>>[];
  final nativeMs = watch.elapsedMilliseconds;
  final seen = sms ? await SmsReader.importedIds() : const <String>{};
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
  watch.reset();
  final readings = await _readAll(store, raw);
  final readingMs = watch.elapsedMilliseconds;
  final messages = [
    for (var i = 0; i < raw.length; i++)
      (
        reading: readings[i],
        sender: raw[i].sender,
        body: raw[i].body,
        dateMs: raw[i].dateMs,
      ),
    // What the phone kept is waiting however old it is.
    for (final n in notices)
      if (_noticeMessage(store, n) case (
        reading: final reading?,
        :final sender,
        :final body,
        :final dateMs,
      ))
        (reading: reading, sender: sender, body: body, dateMs: dateMs),
  ];
  var timed = !kDebugMode;
  return ([
    Map<String, bool?> answers = const {},
    Map<String, bool?> ways = const {},
  ]) {
    final sorting = Stopwatch()..start();
    final sorted = sortCaptures(
      messages: messages,
      known: store.captures,
      entries: store.transactions,
      mine: store.ownAccounts,
      notMine: store.notOwnAccounts,
      trusted: trusted,
      answers: answers,
      ways: ways,
    );
    if (!timed) {
      timed = true;
      // Times and a count only, never content.
      debugPrint(
        'SMS scan: native $nativeMs ms, reading $readingMs ms, '
        'sorting ${sorting.elapsedMilliseconds} ms, ${messages.length} messages',
      );
    }
    return sorted;
  };
}

({SmsReading? reading, String sender, String body, int dateMs}) _noticeMessage(
  ExpenseStore store,
  AppNotice n,
) {
  final reading = _safely(
    () => readNotice(
      id: n.id,
      package: n.package,
      label: n.label,
      title: n.title,
      text: n.text,
      dateMs: n.dateMs,
      currency: store.currency,
    ),
  );
  return (
    reading: reading,
    sender: n.package,
    // A left-out one has no candidate to carry the text.
    body: reading?.candidate?.body ?? '${n.title}\n${n.text}'.trim(),
    dateMs: n.dateMs,
  );
}

/// The app payments the phone keeps. Those that are no payment at all, one-time
/// codes and those already decided are dropped on the way. [quick] only reads
/// how things stand: no wait for a stopped listener, no list of apps.
Future<List<AppNotice>> waitingNotices(
  ExpenseStore store, {
  bool quick = false,
}) async {
  await (quick ? payApps.refreshStatus() : payApps.refresh());
  if (!payApps.on) return const [];
  final status = {for (final r in store.captures) r.id: r.status};
  final keep = <AppNotice>[];
  final drop = <String>[];
  for (final n in await payApps.waiting()) {
    final message = _noticeMessage(store, n);
    final reading = message.reading;
    // Kept for a version that can read it.
    if (reading == null) {
      keep.add(n);
      continue;
    }
    if (reading.candidate == null) {
      reading.leftOut == null || reading.leftOut == LeftOut.code
          ? drop.add(n.id)
          : keep.add(n);
      continue;
    }
    final id = captureId(message.sender, message.body, message.dateMs);
    final decided =
        const {'added', 'skipped', 'moved'}.contains(status[id]) &&
        status[chargeId(id)] != 'held';
    decided && !payApps.held.contains(n.id) ? drop.add(n.id) : keep.add(n);
  }
  await payApps.drop(drop);
  return keep;
}

/// On open and resume. Auto adds what it may; Manual never reads the inbox and
/// only counts the app payments. Returns the ids of the entries added.
Future<List<String>> captureOnOpen(ExpenseStore store) async {
  if (!store.loaded) return const [];
  final notices = await waitingNotices(store);
  if (store.smsMode == 'auto') {
    return runAutoCapture(store, notices: notices);
  }
  if (payApps.on) {
    final sorted = await readCaptures(store, sms: false, notices: notices);
    // Nothing of an app is trusted, so this is every ready and check row.
    store.smsToCheck = sorted.waiting(true);
  }
  return const [];
}

/// One index of past entries per store and scan.
final _guessers = Expando<CategoryGuesser>();

/// The category the entry made from [row] gets.
String captureCategory(ExpenseStore store, CaptureRow row) {
  final c = row.candidate;
  if ((row.isCharge || (c.merchant.isEmpty && c.note == kBankCharge)) &&
      store.categories.any((x) => x.id == 'other')) {
    return 'other';
  }
  // A file may name the category itself.
  if (c.category.isNotEmpty) {
    final wanted = c.category.trim().toLowerCase();
    for (final x in store.categories) {
      if ((x.type == 'income') == c.isIncome &&
          x.name.trim().toLowerCase() == wanted) {
        return x.id;
      }
    }
  }
  final guesser = _guessers[store] ??= CategoryGuesser(
    categories: store.categories,
    rules: store.categoryRules,
    entries: store.transactions,
  );
  return guesser.guess(
    merchant: c.merchant,
    note: c.kind == MoneyKind.refund && c.note.isEmpty ? 'refund' : c.note,
    body: c.body,
    income: c.isIncome,
  );
}

/// The payment method a file names, else the usual one for the mode.
String _accountId(ExpenseStore store, SmsCandidate c) {
  final wanted = c.account.trim().toLowerCase();
  if (wanted.isNotEmpty) {
    for (final a in store.activeAccounts) {
      if (a.name.trim().toLowerCase() == wanted) return a.id;
    }
  }
  return store.accountIdForModeOrDefault(c.mode);
}

/// Forgets what was learned from entries before a new scan or import.
void resetCategoryGuesses(ExpenseStore store) => _guessers[store] = null;

/// The entries and records for the rows picked. A category in [categories],
/// by record id, wins. A row whose direction is unknown makes nothing.
({List<Txn> entries, List<CaptureRecord> records}) buildCaptured(
  ExpenseStore store,
  List<CaptureRow> picks, {
  Map<String, String> categories = const {},
}) {
  final entries = <Txn>[];
  final records = <CaptureRecord>[];
  for (final row in picks) {
    if (row.askWay) continue;
    final c = row.candidate;
    // Only an expense has a merchant; who sent money goes into the note.
    final note = c.isIncome && c.merchant.isNotEmpty
        ? ['From ${c.merchant}', if (c.note.isNotEmpty) c.note].join(' · ')
        : c.note;
    final entry = Txn(
      id: const Uuid().v4(),
      type: c.isIncome ? 'income' : 'expense',
      amount: c.amount,
      categoryId: categories[row.record.id] ?? captureCategory(store, row),
      date: c.date.millisecondsSinceEpoch,
      note: note,
      mode: c.mode,
      accountId: _accountId(store, c),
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
  List<AppNotice> notices = const [],
}) async {
  if (!store.loaded || store.smsMode != 'auto') return const [];
  final sms = await SmsReader.hasPermission();
  if (!sms && notices.isEmpty) {
    if (payApps.on) store.smsToCheck = 0;
    return const [];
  }
  // Already on Auto before the switch-on time was kept: start from now.
  if (store.smsAutoSince == 0) {
    await store.setSmsAutoSince(DateTime.now().millisecondsSinceEpoch);
  }
  // A day earlier, so a pair or a repeat that straddles the start is seen.
  final CaptureSorted sorted;
  try {
    sorted = await readCaptures(
      store,
      sinceMs: store.smsAutoSince - const Duration(days: 1).inMilliseconds,
      trusted: trusted,
      sms: sms,
      notices: notices,
    );
  } on SmsReadFailed {
    // The next open tries again; what waited stays counted.
    return const [];
  }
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
  // An app payment waits until it is checked, however old.
  bool counts(CaptureRow r) =>
      r.candidate.source.isNotEmpty || fresh(r.candidate.date);
  final waiting = [
    for (final r in sorted.check)
      if (counts(r)) r,
    for (final r in sorted.ready)
      if (!r.trusted && counts(r)) r,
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

/// Refused, maybe for good: the way out is the system settings.
void showSmsPermissionNeeded(ScaffoldMessengerState messenger) =>
    AppSnackBar.action(
      messenger,
      'SMS permission needed - enable it to scan texts.',
      icon: AppIcons.sms,
      actionLabel: 'Open settings',
      onAction: SmsReader.openSettings,
    );

/// Set while a scan is reading, so a second tap opens no second sheet.
bool _scanning = false;

/// Check payments: the SMS and the app payments, from the tracking page and
/// Home's menu. What it finds is added only from the review sheet.
Future<void> scanSmsNow(BuildContext context, ExpenseStore store) async {
  if (_scanning) return;
  _scanning = true;
  final _Found found;
  try {
    final result = await _scan(context, store);
    if (result == null) return;
    found = result;
  } finally {
    _scanning = false;
  }
  if (!context.mounted) return;
  await showSmsReviewSheet(
    context,
    store: store,
    sorter: found.sorter,
    messenger: ScaffoldMessenger.of(context),
    notices: found.notices,
  );
}

/// [notices]: the ids of the kept notifications that were read.
typedef _Found = ({CaptureSorter sorter, List<String> notices});

/// Null when there is nothing to show.
Future<_Found?> _scan(BuildContext context, ExpenseStore store) async {
  final messenger = ScaffoldMessenger.of(context);
  // Still there when the screen that asked has closed.
  final root = Navigator.maybeOf(context)?.context ?? context;
  final notices = await waitingNotices(store);
  final apps = payApps.reading;
  // With app payments on, a check never asks for the SMS.
  final bool sms;
  if (apps) {
    sms = await SmsReader.hasPermission();
  } else {
    if (!context.mounted) return null;
    sms = await askForSms(context);
    if (!sms) return null;
  }
  if (!context.mounted) return null;
  // Only said when the wait can be felt.
  final slow = sms
      ? Timer(const Duration(milliseconds: 400), () {
          AppSnackBar.showOn(
            messenger,
            'Reading SMS…',
            duration: const Duration(seconds: 1),
          );
        })
      : null;
  final CaptureSorter sorter;
  try {
    sorter = await openCaptures(store, sms: sms, notices: notices);
  } on SmsReadFailed {
    AppSnackBar.action(
      messenger,
      'Could not read your messages.',
      icon: AppIcons.sms,
      actionLabel: 'Try again',
      onAction: () {
        if (root.mounted) scanSmsNow(root, store);
      },
    );
    return null;
  } finally {
    slow?.cancel();
  }
  final ids = [for (final n in notices) n.id];
  final sorted = sorter();
  if (sorted.ready.isEmpty &&
      sorted.check.isEmpty &&
      sorted.moved.isEmpty &&
      sorted.leftOut.isEmpty) {
    store.smsToCheck = 0;
    // What the owner left out is still worth opening the sheet for.
    if (sorted.skipped.isEmpty) {
      // Only repeats of what is already added.
      await payApps.drop(ids.where((id) => !payApps.held.contains(id)));
      AppSnackBar.showOn(
        messenger,
        apps ? 'No new payments found.' : 'No new bank/wallet SMS found.',
      );
      return null;
    }
  }
  return (sorter: sorter, notices: ids);
}
