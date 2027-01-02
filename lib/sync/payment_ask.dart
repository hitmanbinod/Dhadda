import 'dart:async';
import 'dart:convert';

import '../format.dart';
import '../store.dart';
import '../widget_bridge.dart';
import '../widgets/category_grid.dart' show saveCategory;
import 'ask_alerts.dart';
import 'capture_sort.dart';
import 'category_guess.dart';
import 'pay_apps.dart';
import 'sms.dart';
import 'sms_scan.dart';

/// "Ask right away": the jobs behind a payment's notification and its sheet.
/// Only the engine that owns the store runs them (AskWorker.kt). A job names a
/// payment by [CaptureRecord.id], which is also its notification's tag, and the
/// message's time; never anything the message said. Every job can run twice.

const _day = 24 * 60 * 60 * 1000;

/// How long "Saved to …" and its Undo stay.
const _savedMs = 30000;

typedef _Job = Map<String, dynamic>;

/// [trusted] is for tests: whose messages Auto may add by itself.
Future<Object?> runAskJob(
  ExpenseStore store,
  Map<String, dynamic> job, {
  bool Function(SmsCandidate) trusted = isTrustedSms,
}) async {
  if (!store.loaded || store.databaseProblem.isNotEmpty) return null;
  final ask = _Asking(store, trusted);
  final before = (store.transactions.length, store.updatedAt, store.captures);
  final Object? answer;
  switch (job['do']) {
    case 'arrived':
      answer = await ask.arrived(job['date'] as int);
    case 'answer':
      answer = await ask.answer(job, '${job['cat']}');
    case 'newCategory':
      answer = await ask.newCategory(job);
    case 'undo':
      answer = await ask.undo(job);
    case 'moved':
      answer = await ask.putAside(job, 'moved');
    case 'skip':
      answer = await ask.putAside(job, 'skipped');
    case 'describe':
      answer = await ask.describe(job);
    default:
      return null;
  }
  if (before.$1 != store.transactions.length ||
      before.$2 != store.updatedAt ||
      !identical(before.$3, store.captures)) {
    await WidgetBridge.refresh();
  }
  return answer;
}

/// A payment as the notification and the sheet know it: saved as [entry], or
/// still the [row] of its message.
class _Payment {
  _Payment(this.key, this.date, {this.entry, this.row, this.charge});

  final String key;
  final int date;
  final Txn? entry;
  final CaptureRow? row;

  /// The row of the charge stated in the same message.
  final CaptureRow? charge;

  bool get income => entry == null
      ? row!.candidate.isIncome
      : entry!.type == 'income';
  double get amount => entry?.amount ?? row!.candidate.amount;

  /// Who or what it was, as short as it can be said.
  String get detail {
    var merchant = entry == null
        ? row!.candidate.merchant
        : entry!.merchant ?? '';
    var note = entry?.note ?? row!.candidate.note;
    // Money received keeps who sent it at the start of the note.
    if (entry != null && merchant.isEmpty && note.startsWith('From ')) {
      final cut = note.indexOf(' · ');
      merchant = note.substring(5, cut < 0 ? note.length : cut);
      note = cut < 0 ? '' : note.substring(cut + 3);
    }
    if (merchant.isNotEmpty && !isGoBetween(merchant)) return merchant;
    return note.isNotEmpty ? note : merchant;
  }
}

/// Filed under Other because nothing said more: still a question.
bool _unsure(Txn entry) =>
    (entry.categoryId == 'other' || entry.categoryId == 'income_other') &&
    !(entry.merchant == null && entry.note == kBankCharge);

CaptureRecord? _record(ExpenseStore store, String id) {
  for (final r in store.captures) {
    if (r.id == id) return r;
  }
  return null;
}

Txn? _entry(ExpenseStore store, String? id) {
  if (id == null || id.isEmpty) return null;
  for (final t in store.transactions) {
    if (t.id == id) return t;
  }
  return null;
}

/// Decided, so its question can go.
bool _decided(ExpenseStore store, String key) {
  final record = _record(store, key);
  if (record == null) return false;
  if (record.status == 'moved' || record.status == 'skipped') return true;
  if (record.status != 'added') return false;
  final entry = _entry(store, record.txnId);
  return entry == null || !_unsure(entry);
}

/// Takes down the questions that were answered inside the app.
Future<void> cancelDecidedAsks(ExpenseStore store) async {
  if (!store.loaded) return;
  for (final n in await askAlerts.shown()) {
    if (n.asks && _decided(store, n.tag)) await askAlerts.cancel(n.tag);
  }
}

/// The app notification behind a row stays until the next open, so that an
/// Undo still finds its words.
void _hold(CaptureRow row) {
  if (row.candidate.source.isNotEmpty) payApps.held.add(row.candidate.id);
}

class _Asking {
  _Asking(this.store, this.trusted);

  final ExpenseStore store;
  final bool Function(SmsCandidate) trusted;

  /// The messages from a day before [date] on, ready to be sorted.
  Future<CaptureSorter?> _open(int date) async {
    final notices = await waitingNotices(store, quick: true);
    final sms = await SmsReader.hasPermission();
    if (!sms && notices.isEmpty) return null;
    try {
      return await openCaptures(
        store,
        sinceMs: date - _day,
        trusted: trusted,
        sms: sms,
        notices: notices,
      );
    } on SmsReadFailed {
      return null;
    }
  }

  static CaptureRow? _row(Iterable<CaptureRow> rows, String id) {
    for (final r in rows) {
      if (r.record.id == id) return r;
    }
    return null;
  }

  Future<_Payment?> _find(_Job job) async {
    final key = '${job['key']}';
    final date = job['date'] as int;
    final record = _record(store, key);
    if (record?.status == 'added') {
      final entry = _entry(store, record!.txnId);
      return entry == null ? null : _Payment(key, date, entry: entry);
    }
    final sorted = (await _open(date))?.call();
    if (sorted == null) return null;
    final rows = [...sorted.ready, ...sorted.check];
    final row = _row(rows, key) ?? _row(sorted.skipped, key);
    if (row == null) return null;
    return _Payment(key, date, row: row, charge: _row(rows, chargeId(key)));
  }

  Future<Object?> _gone(_Job job) async {
    await askAlerts.cancel('${job['key']}');
    return null;
  }

  // ---------- what the notification says ----------

  String _title(_Payment p) {
    if (store.hidesAmounts) {
      return p.income ? 'Money received' : 'Payment made';
    }
    return '${p.income ? 'Received' : 'Spent'} ${money(p.amount)}';
  }

  static String _join(List<String> parts) =>
      parts.where((s) => s.isNotEmpty).join(' · ');

  String _amountLine(_Payment p) =>
      _join([if (!store.hidesAmounts) money(p.amount), p.detail]);

  static Map<String, Object?> _ref(_Payment p) => {
    'key': p.key,
    'date': p.date,
  };

  /// Two categories to answer with: the guess when there is one, what similar
  /// payments got, the most used lately, then the list.
  List<Category> _suggest(_Payment p) {
    final type = p.income ? 'income' : 'expense';
    final usable = [
      for (final c in store.categoriesOf(type))
        if (c.id != 'other' && c.id != 'income_other') c,
    ];
    final row = p.row;
    resetCategoryGuesses(store);
    final guesser = CategoryGuesser(
      categories: store.categories,
      rules: store.categoryRules,
      entries: store.transactions,
    );
    final since = DateTime.now().millisecondsSinceEpoch - 90 * _day;
    final uses = <String, int>{};
    for (final t in store.transactions) {
      if (t.type == type && t.date >= since) {
        uses[t.categoryId] = (uses[t.categoryId] ?? 0) + 1;
      }
    }
    final order = [
      if (row != null) captureCategory(store, row),
      ...guesser.ranked(
        merchant: row?.candidate.merchant ?? p.entry?.merchant ?? '',
        note: row?.candidate.note ?? p.entry?.note ?? '',
        income: p.income,
      ),
      ...uses.keys.toList()..sort((a, b) => uses[b]!.compareTo(uses[a]!)),
      for (final c in usable) c.id,
    ];
    final byId = {for (final c in usable) c.id: c};
    return [
      for (final id in order.toSet())
        ?byId[id],
    ].take(2).toList();
  }

  /// The question, or what was added by itself.
  Future<void> _showState(_Payment p, {bool silent = false}) async {
    final question = p.entry == null || _unsure(p.entry!);
    final tap = jsonEncode(_ref(p));
    final detail = p.detail;
    await askAlerts.show({
      'tag': p.key,
      'title': _title(p),
      'text': question
          ? _join([detail, 'What was this for?'])
          : _join([store.categoryOf(p.entry!.categoryId).name, detail]),
      'big': question
          ? [if (detail.isNotEmpty) detail, 'What was this for?'].join('\n')
          : '',
      'publicTitle': 'New payment',
      'asks': question,
      'silent': silent,
      'timeoutMs': 0,
      'tap': tap,
      'actions': [
        if (question) ...[
          for (final c in _suggest(p))
            {
              'label': c.name,
              'job': jsonEncode({'do': 'answer', ..._ref(p), 'cat': c.id}),
              'open': false,
            },
          {'label': 'More', 'job': tap, 'open': true},
        ] else
          {'label': 'Change', 'job': tap, 'open': true},
      ],
    });
  }

  /// "Saved to …" with its Undo, which does the job [undo].
  Future<void> _showDone(
    _Payment p,
    String title,
    Map<String, Object?> undo,
  ) => askAlerts.show({
    'tag': p.key,
    'title': title,
    'text': _amountLine(p),
    'big': '',
    'publicTitle': 'New payment',
    'asks': false,
    'silent': true,
    'undo': true,
    'timeoutMs': _savedMs,
    'actions': [
      {
        'label': 'Undo',
        'job': jsonEncode({'do': 'undo', ..._ref(p), ...undo}),
        'open': false,
      },
    ],
  });

  // ---------- the jobs ----------

  Future<Object?> arrived(int date) async {
    final sorter = await _open(date);
    if (sorter == null) return null;
    final sorted = sorter();
    final rows = [...sorted.ready, ...sorted.check];
    for (final row in rows) {
      if (row.record.date != date || row.isCharge || row.askWay) continue;
      if (row.doubt == Doubt.duplicate || row.doubt == Doubt.unclear) continue;
      final key = row.record.id;
      final was = _record(store, key)?.status;
      if (const {'added', 'moved', 'skipped'}.contains(was)) continue;
      final auto =
          store.smsMode == 'auto' &&
          sorted.ready.contains(row) &&
          row.trusted &&
          date >= store.smsAutoSince;
      if (!auto) {
        await _showState(_Payment(key, date, row: row));
        continue;
      }
      final charge = _row(sorted.ready, chargeId(key));
      final built = buildCaptured(store, [
        row,
        if (charge != null && charge.trusted) charge,
      ]);
      _hold(row);
      if (!await store.saveCaptured(
        entries: built.entries,
        records: built.records,
      )) {
        continue;
      }
      // The one kept: a run at the same time may have been first.
      final entry = _entry(store, _record(store, key)?.txnId);
      if (entry != null) {
        await _showState(_Payment(key, date, entry: entry));
      }
    }
    await _dropStale(sorter());
    return null;
  }

  /// Takes down questions about payments that turned out to be decided, moved
  /// or the same one told twice.
  Future<void> _dropStale(CaptureSorted sorted) async {
    final stale = {
      for (final r in sorted.check)
        if (r.doubt == Doubt.duplicate) r.record.id,
      for (final m in sorted.moved)
        for (final r in m.records) r.id,
    };
    for (final n in await askAlerts.shown()) {
      if (n.asks && (stale.contains(n.tag) || _decided(store, n.tag))) {
        await askAlerts.cancel(n.tag);
      }
    }
  }

  Future<Object?> answer(_Job job, String cat) async {
    final p = await _find(job);
    if (p == null) return _gone(job);
    final type = p.income ? 'income' : 'expense';
    if (!store.categoriesOf(type).any((c) => c.id == cat)) return null;
    final Txn entry;
    final Map<String, Object?> undo;
    final old = p.entry;
    if (old != null) {
      // The same button pressed twice: the first notice's Undo still holds.
      if (old.categoryId == cat &&
          (await askAlerts.shown()).any((n) => n.tag == p.key && n.undo)) {
        return null;
      }
      if (old.categoryId != cat &&
          !await store.updateTransaction(old.id, categoryId: cat)) {
        return null;
      }
      entry = _entry(store, old.id)!;
      undo = {'what': 'changed', 'cat': old.categoryId};
    } else {
      _hold(p.row!);
      final built = buildCaptured(
        store,
        [p.row!, ?p.charge],
        categories: {p.key: cat},
      );
      if (!await store.saveCaptured(
        entries: built.entries,
        records: built.records,
      )) {
        return null;
      }
      final made = _entry(store, _record(store, p.key)?.txnId);
      if (made == null) return _gone(job);
      entry = made;
      undo = {'what': 'added'};
    }
    await _showDone(
      _Payment(p.key, p.date, entry: entry),
      'Saved to ${store.categoryOf(entry.categoryId).name}',
      undo,
    );
    return null;
  }

  Future<Object?> newCategory(_Job job) async {
    final p = await _find(job);
    if (p == null) return _gone(job);
    final type = p.income ? 'income' : 'expense';
    final name = '${job['name']}'.trim();
    if (name.isEmpty) return null;
    // Run twice, the category made the first time is used.
    final id =
        store
            .categoriesOf(type)
            .where((c) => c.name.toLowerCase() == name.toLowerCase())
            .firstOrNull
            ?.id ??
        await saveCategory(
          store,
          name: name,
          type: type,
          icon: job['icon'] as int?,
          color: job['color'] as int?,
          emoji: job['emoji'] as String?,
        );
    return id == null ? null : answer(job, id);
  }

  /// "Moved between my accounts" and "Not an expense".
  Future<Object?> putAside(_Job job, String status) async {
    final key = '${job['key']}';
    final fee = chargeId(key);
    var p = await _find(job);
    final record = _record(store, key);
    // Done already, by the first run of this job or inside the app.
    if (p == null && record?.status != status) return _gone(job);
    final records = <CaptureRecord>[];
    final entry = p?.entry;
    if (entry != null) {
      // Taking a split entry away would take what others owe with it.
      if (store.splitsOf(entry.id).isNotEmpty) return null;
      // A move between own accounts can still have cost a real charge.
      final charge = status == 'skipped'
          ? _entry(store, _record(store, fee)?.txnId)
          : null;
      if (!await store.undoCaptured([entry.id, ?charge?.id])) return null;
      records.addAll([
        _record(store, key)!.copyWith(status: status),
        if (charge != null) _record(store, fee)!.copyWith(status: status),
      ]);
    } else if (p != null) {
      _hold(p.row!);
      records.addAll([
        p.row!.record.copyWith(status: status),
        // Moved: the charge still waits to be checked.
        ?p.charge?.record.copyWith(
          status: status == 'skipped' ? status : 'held',
        ),
      ]);
    }
    if (records.isNotEmpty &&
        !await store.saveCaptured(entries: const [], records: records)) {
      return null;
    }
    p ??= _Payment(
      key,
      job['date'] as int,
      row: await _rowAgain(job),
    );
    if (p.entry == null && p.row == null) return null;
    await _showDone(
      p,
      status == 'moved' ? 'Not counted as spending' : 'Not added',
      {'what': status},
    );
    return null;
  }

  /// The row of a payment already put aside, for its notice.
  Future<CaptureRow?> _rowAgain(_Job job) async {
    final key = '${job['key']}';
    final sorted = (await _open(job['date'] as int))?.call();
    return sorted == null ? null : _row(sorted.skipped, key);
  }

  Future<Object?> undo(_Job job) async {
    final key = '${job['key']}';
    final fee = chargeId(key);
    switch (job['what']) {
      case 'changed':
        final entry = _entry(store, _record(store, key)?.txnId);
        if (entry == null) return _gone(job);
        final cat = '${job['cat']}';
        if (entry.categoryId != cat &&
            !await store.updateTransaction(entry.id, categoryId: cat)) {
          return null;
        }
      case 'added':
        final made = _record(store, key)?.txnId ?? '';
        if (store.splitsOf(made).isNotEmpty) return null;
        if (!await store.undoCaptured([
          made,
          _record(store, fee)?.txnId ?? '',
        ])) {
          return null;
        }
      default:
        final back = [
          for (final r in store.captures)
            if ((r.id == key || r.id == fee) &&
                (r.status == 'moved' || r.status == 'skipped'))
              r.copyWith(status: 'held'),
        ];
        if (back.isNotEmpty &&
            !await store.saveCaptured(entries: const [], records: back)) {
          return null;
        }
    }
    final p = await _find(job);
    if (p == null) return _gone(job);
    await _showState(p, silent: true);
    return null;
  }

  /// What the sheet shows. It has no store of its own.
  Future<Object?> describe(_Job job) async {
    final p = await _find(job);
    if (p == null) return _gone(job);
    final type = p.income ? 'income' : 'expense';
    final entry = p.entry;
    return <String, Object?>{
      ..._ref(p),
      'subtitle': _join([_title(p), p.detail]),
      'income': p.income,
      'selected': entry == null || _unsure(entry) ? null : entry.categoryId,
      'categories': [for (final c in store.categoriesOf(type)) c.toJson()],
      'emoji': Map<String, String>.of(store.categoryEmoji),
      'symbol': displaySymbol(),
      'theme': <String, Object?>{
        'seed': store.accentSeed,
        'mode': store.themeMode,
        'look': store.look.id,
        'pureBlack': store.pureBlack,
        'font': store.font.id,
      },
    };
  }
}
