// "Did you pay?": what the phone remembers after opening a payment app, and the
// payment text that may answer it. Kept on this phone only, never synced or
// backed up. Nothing here records money.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../plan_math.dart';
import '../store.dart';
import 'pay_apps.dart';
import 'sms.dart';

const kBillPendingKey = 'bill_pay_pending';

/// How long after the tap the question still opens by itself on a return.
const kBillAskWindow = Duration(minutes: 30);

/// How long automatic SMS import leaves the payment text to the question.
const kBillSmsHold = Duration(days: 3);

/// A second tap within this is the same attempt: a text newer than the first
/// one still counts.
const kBillSameAttempt = Duration(hours: 24);

/// One bill whose payment app was opened and not yet answered.
class BillPending {
  final String billId;

  /// AD 'yyyy-mm-dd' of the cycle being paid.
  final String due;

  /// Texts newer than this may be the payment.
  final DateTime tappedAt;
  final DateTime lastTap;
  final String payApp;

  /// The question has been shown once.
  final bool asked;

  /// Texts the owner said were not this payment.
  final Set<String> rejected;

  const BillPending({
    required this.billId,
    required this.due,
    required this.tappedAt,
    required this.lastTap,
    this.payApp = '',
    this.asked = false,
    this.rejected = const {},
  });

  BillPending copyWith({bool? asked, Set<String>? rejected}) => BillPending(
    billId: billId,
    due: due,
    tappedAt: tappedAt,
    lastTap: lastTap,
    payApp: payApp,
    asked: asked ?? this.asked,
    rejected: rejected ?? this.rejected,
  );

  Map<String, dynamic> toJson() => {
    'billId': billId,
    'due': due,
    'tappedAt': tappedAt.millisecondsSinceEpoch,
    'lastTap': lastTap.millisecondsSinceEpoch,
    'payApp': payApp,
    'asked': asked,
    'rejected': rejected.toList(),
  };

  static BillPending? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final billId = raw['billId'], due = raw['due'];
    final tapped = raw['tappedAt'];
    if (billId is! String || due is! String || tapped is! int) return null;
    final last = raw['lastTap'];
    final rejected = raw['rejected'];
    return BillPending(
      billId: billId,
      due: due,
      tappedAt: DateTime.fromMillisecondsSinceEpoch(tapped),
      lastTap: DateTime.fromMillisecondsSinceEpoch(last is int ? last : tapped),
      payApp: '${raw['payApp'] ?? ''}',
      asked: raw['asked'] == true,
      rejected: rejected is List
          ? {for (final id in rejected) '$id'}
          : const {},
    );
  }
}

Bill? billById(ExpenseStore store, String id) {
  for (final b in store.bills) {
    if (b.id == id) return b;
  }
  return null;
}

/// The pending questions, one per bill.
class BillPay extends ChangeNotifier {
  BillPay._();
  static final BillPay instance = BillPay._();

  Map<String, BillPending> _all = {};
  String _stored = '';

  /// Reads the phone's copy. Safe to call often.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(kBillPendingKey) ?? '';
      if (text == _stored) return;
      final next = <String, BillPending>{};
      if (text.isNotEmpty) {
        final raw = jsonDecode(text);
        if (raw is List) {
          for (final row in raw) {
            final p = BillPending.fromJson(row);
            if (p != null) next[p.billId] = p;
          }
        }
      }
      _stored = text;
      _all = next;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      // Encoded and marked as read in one step, so a [load] running
      // meanwhile cannot put the old copy back.
      final text = _all.isEmpty
          ? ''
          : jsonEncode([for (final p in _all.values) p.toJson()]);
      _stored = text;
      await prefs.setString(kBillPendingKey, text);
    } catch (_) {}
  }

  /// What is remembered for [billId], answered or not.
  BillPending? markerOf(String billId) => _all[billId];

  /// The question waiting on [billId]: null when the bill is gone or that
  /// cycle is already paid or skipped.
  BillPending? pendingFor(ExpenseStore store, String billId) {
    final p = _all[billId];
    if (p == null) return null;
    final bill = billById(store, billId);
    final due = parseIsoDay(p.due);
    if (bill == null || due == null) return null;
    if (isBillPaid(bill, due, store.transactions)) return null;
    return isBillSkipped(bill, due) ? null : p;
  }

  /// True when the question on [billId] is about the cycle of [due].
  bool isWaitingOn(ExpenseStore store, String billId, DateTime due) {
    final p = pendingFor(store, billId);
    final bill = billById(store, billId);
    if (p == null || bill == null) return false;
    return billCycleKey(bill, parseIsoDay(p.due)!) == billCycleKey(bill, due);
  }

  /// The payment app is about to open for [due] of [billId].
  Future<void> mark(
    String billId,
    DateTime due,
    DateTime now,
    String payApp,
  ) async {
    await load();
    final old = _all[billId];
    final same =
        old != null &&
        old.due == isoDay(due) &&
        now.difference(old.lastTap) < kBillSameAttempt;
    _all[billId] = BillPending(
      billId: billId,
      due: isoDay(due),
      tappedAt: same ? old.tappedAt : now,
      lastTap: now,
      payApp: payApp,
      rejected: same ? old.rejected : const {},
    );
    await _save();
  }

  Future<void> put(BillPending pending) async {
    await load();
    _all[pending.billId] = pending;
    await _save();
  }

  /// The question was answered: forget it and drop the notification.
  Future<void> clear(String billId) async {
    await load();
    if (_all.remove(billId) != null) await _save();
    await PayApps.cancelDetails(billId);
  }

  /// Forgets questions whose cycle is paid or skipped by other means. A
  /// deleted bill's question only loses its notification for a day, so that
  /// Undo of the delete brings it back.
  Future<void> prune(ExpenseStore store, DateTime now) async {
    // Before the data is in, every bill would look deleted.
    if (!store.loaded || store.databaseProblem.isNotEmpty) return;
    for (final p in _all.values.toList()) {
      if (pendingFor(store, p.billId) != null) continue;
      if (billById(store, p.billId) == null &&
          now.difference(p.lastTap) < kBillSameAttempt) {
        await PayApps.cancelDetails(p.billId);
      } else {
        await clear(p.billId);
      }
    }
  }

  static List<SmsCandidate> _parse(
    ExpenseStore store,
    List<Map<String, dynamic>> rows,
  ) {
    final out = <SmsCandidate>[];
    for (final r in rows) {
      final id = '${r['id'] ?? ''}';
      final date = r['date'];
      // Without its time a text cannot be shown to be newer than the tap.
      if (id.isEmpty || date is! int) continue;
      final c = parseSms(
        id: id,
        sender: '${r['sender'] ?? ''}',
        body: '${r['body'] ?? ''}',
        dateMs: date,
        allowedSenders: store.smsSenders,
      );
      if (c != null) out.add(c);
    }
    return out;
  }

  /// The payment text to offer for [pending], or null. Reads only when the
  /// SMS permission is already granted.
  Future<SmsCandidate?> findText(
    ExpenseStore store,
    Bill bill,
    BillPending pending,
  ) async {
    try {
      if (!await SmsReader.hasPermission()) return null;
      final rows = await SmsReader.readInbox(limit: 100);
      return pickBillPayment(
        _parse(store, rows),
        tappedAt: pending.tappedAt,
        importedIds: {...await SmsReader.importedIds(), ...pending.rejected},
        expected: bill.varies ? null : bill.amount,
      );
    } catch (_) {
      return null;
    }
  }

  /// The texts automatic import must leave alone, because a waiting question
  /// will offer them: importing one first and then "Mark paid" would record
  /// the money twice.
  Future<Set<String>> heldSmsIds(
    ExpenseStore store,
    List<Map<String, dynamic>> rows,
    DateTime now,
  ) async {
    await load();
    final held = <String>{};
    if (_all.isEmpty) return held;
    final found = _parse(store, rows);
    final imported = await SmsReader.importedIds();
    for (final billId in _all.keys.toList()) {
      final p = pendingFor(store, billId);
      final bill = billById(store, billId);
      if (p == null || bill == null) continue;
      if (now.difference(p.lastTap) > kBillSmsHold) continue;
      final text = pickBillPayment(
        found,
        tappedAt: p.tappedAt,
        importedIds: {...imported, ...p.rejected, ...held},
        expected: bill.varies ? null : bill.amount,
      );
      if (text != null) held.add(text.id);
    }
    return held;
  }
}
