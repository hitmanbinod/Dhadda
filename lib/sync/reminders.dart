import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../app_dates.dart';
import '../calendar/period.dart';
import '../format.dart';
import '../models.dart';
import '../plan_math.dart';
import '../review_math.dart';
import '../store.dart';

/// One-time OS reminders for lent / borrowed entries and bills.
/// Everything is best-effort: no throw ever escapes,
/// so a notification failure can never break expenses or sync.
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Notification ids currently believed to be scheduled (per process).
  /// Lets refresh() cancel only stale entries instead of cancelAll(),
  /// so a mid-refresh failure can no longer wipe every reminder.
  static final Set<int> _active = <int>{};

  static const _channelId = 'loan_reminders';
  static const _channelName = 'Loan reminders';
  static const _billChannelId = 'bill_reminders';
  static const _billChannelName = 'Bill reminders';
  static const _billPayload = 'bill:';
  static const _reviewChannelId = 'monthly_review';
  static const _reviewChannelName = 'Monthly review';
  static const _reviewPayload = 'review:';

  /// Bill id a tapped reminder asks to open. The shell consumes it (sets it
  /// back to null) once the PIN gate allows.
  static final ValueNotifier<String?> openBill = ValueNotifier<String?>(null);

  /// The first day ('yyyy-mm-dd') of the month a tapped review reminder is
  /// about. Consumed by the shell, as [openBill].
  static final ValueNotifier<String?> openReview = ValueNotifier<String?>(null);

  /// Stable notification id per entry (Android needs a positive int).
  static int idFor(String loanId) {
    final id = loanId.hashCode & 0x7fffffff;
    return id == 0 ? 1 : id;
  }

  /// [idFor] of [key], stepped to the next free id when already in [taken]
  /// (which gains the result).
  @visibleForTesting
  static int freeId(String key, Set<int> taken) {
    var id = idFor(key);
    while (!taken.add(id)) {
      id = id == 0x7fffffff ? 1 : id + 1;
    }
    return id;
  }

  static bool _tzReady = false;
  static Future<void>? _tzInit;

  /// Loads the time zone database and the device zone. Lazy and one-time:
  /// the database deserialise costs tens of ms, so it only runs when a
  /// reminder is actually about to be scheduled (something uses `tz.local`).
  static Future<void> _ensureTz() {
    if (_tzReady) return Future<void>.value();
    return _tzInit ??= () async {
      tzdata.initializeTimeZones();
      try {
        final zone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zone.identifier));
      } catch (_) {}
      _tzReady = true;
    }();
  }

  static Future<void> _ensure() async {
    if (_ready) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (r) => _open(r.payload),
    );
    _ready = true;
  }

  /// Loan reminders carry no payload: tapping one only opens the app.
  static void _open(String? payload) {
    if (payload == null) return;
    if (payload.startsWith(_billPayload)) {
      openBill.value = payload.substring(_billPayload.length);
    } else if (payload.startsWith(_reviewPayload)) {
      openReview.value = payload.substring(_reviewPayload.length);
    }
  }

  static bool _launchChecked = false;

  /// A tap that cold-started the app never reaches the callback above; read it
  /// from the launch details, once per process. Never throws.
  static Future<void> checkLaunch() async {
    if (kIsWeb || _launchChecked) return;
    _launchChecked = true;
    try {
      await _ensure();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        _open(launch.notificationResponse?.payload);
      }
    } catch (_) {}
  }

  static AndroidNotificationDetails _details() =>
      const AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription:
            'Nudges to ask for lent money or return borrowed money',
        importance: Importance.max,
        priority: Priority.high,
        // The body carries an amount and a counterparty name. Without this,
        // Android renders both on the lock screen and in the shade -- the one
        // place a phone is most likely to be shoulder-surfed or photographed.
        // `private` redacts it there and shows it normally once unlocked;
        // `secret` would hide it everywhere, which is too much.
        visibility: NotificationVisibility.private,
      );

  static AndroidNotificationDetails _billDetails() =>
      const AndroidNotificationDetails(
        _billChannelId,
        _billChannelName,
        channelDescription: 'Nudges before a bill is due',
        importance: Importance.max,
        priority: Priority.high,
        // As loans: the lock screen shows no bill name or amount.
        visibility: NotificationVisibility.private,
      );

  /// Whether the OS currently grants exact-alarm access. Never throws;
  /// false means scheduling falls back to inexact (may arrive late).
  /// Android 14+ does not pre-grant this on fresh installs: the user
  /// must enable "Alarms & reminders" special access for Dhadda.
  static Future<bool> canUseExactAlarms() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system "Alarms & reminders" access screen so the user can
  /// grant exact-alarm access in context. Never throws.
  static Future<void> requestExactAlarmAccess() async {
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  static String _title(Loan l) =>
      l.isBorrowed ? 'Return money' : 'Ask for money';
  static String _body(ExpenseStore store, Loan l) {
    final amount = money(l.pending);
    return l.isBorrowed
        ? 'You still owe ${l.person} $amount - time to return it.'
        : '${l.person} still owes you $amount - time to ask.';
  }

  static Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime when,
    required AndroidNotificationDetails details,
    String? payload,
  }) async {
    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      androidScheduleMode: mode,
      notificationDetails: NotificationDetails(android: details),
      payload: payload,
    );
    // Exact alarms for explicit user reminders; inexact fallback keeps
    // the reminder (possibly late) instead of losing it when access is
    // denied, unavailable, or revoked between check and schedule.
    final exact = await canUseExactAlarms();
    try {
      await schedule(
        exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      if (!exact) rethrow;
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  static Future<void> _scheduleOne(ExpenseStore store, Loan l) async {
    if (l.settled || l.remindAt <= 0) {
      await _plugin.cancel(id: idFor(l.id));
      return;
    }
    final when = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, l.remindAt);
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) {
      // Moment already passed: nothing to fire, clear any stale entry.
      await _plugin.cancel(id: idFor(l.id));
      return;
    }
    await _schedule(
      id: idFor(l.id),
      title: _title(l),
      body: _body(store, l),
      when: when,
      details: _details(),
    );
  }

  static String _billTitle(Bill b) {
    final lead = switch (b.remindDays) {
      0 => 'today',
      1 => 'tomorrow',
      7 => 'in 1 week',
      final days => 'in $days days',
    };
    return '${b.name} due $lead';
  }

  static String _billBody(ExpenseStore store, Bill b) {
    final payment = store.accountName(b.effectiveAccountId);
    return store.hidesAmounts
        ? payment
        : '${money(b.amount)} · $payment';
  }

  static AndroidNotificationDetails _reviewDetails() =>
      const AndroidNotificationDetails(
        _reviewChannelId,
        _reviewChannelName,
        channelDescription: 'A nudge when a month\'s review is ready',
      );

  static ExpenseStore? _next;
  static bool _nextAsks = false;
  static Future<void>? _running;

  /// Rebuilds every reminder from current data: call on boot, on resume, and
  /// after any loan or bill change. Calls that arrive while one is running are
  /// folded into a single further run, so two never interleave.
  ///
  /// [askPermission] is only for the start of the app and for a tap that sets
  /// or turns on a reminder. Never pass it on resume: Android's question is a
  /// window of its own, so the app resumes after every answer, and a question
  /// refused for good is answered at once. Asking on resume then never ends,
  /// and Android removes the app ("rapid activity launch").
  static Future<void> refresh(
    ExpenseStore store, {
    bool askPermission = false,
  }) {
    if (kIsWeb) return Future<void>.value();
    _next = store;
    _nextAsks = _nextAsks || askPermission;
    return _running ??= _drain();
  }

  static Future<void> _drain() async {
    try {
      while (_next != null) {
        final store = _next!;
        final ask = _nextAsks;
        _next = null;
        _nextAsks = false;
        await _refresh(store, ask);
      }
    } finally {
      _running = null;
    }
  }

  static bool _seeded = false;

  /// Diff-based: only stale ids (deleted/settled/disabled/past) are
  /// cancelled, each reminder is rescheduled independently, and the active
  /// set is only updated with what actually scheduled — a failure part
  /// way through leaves every other reminder untouched.
  static Future<void> _refresh(ExpenseStore store, bool askPermission) async {
    // Before the data is in, everything would look deleted.
    if (!store.loaded || store.databaseProblem.isNotEmpty) return;
    try {
      await _ensure();
      if (askPermission) {
        try {
          await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission();
        } catch (_) {}
      }
      // Reminders left pending by an earlier run of the app, so that one for
      // something since deleted is cancelled too.
      if (!_seeded) {
        try {
          final pending = await _plugin.pendingNotificationRequests();
          _active.addAll(pending.map((p) => p.id));
          _seeded = true;
        } catch (_) {}
      }
      final now = DateTime.now();
      final bills = [
        for (final b in store.bills)
          if (nextBillReminder(b, store.transactions, now: now) case final next?)
            (bill: b, at: next.at),
      ]..sort((a, b) => a.bill.id.compareTo(b.bill.id));
      // The time zone database is loaded only when something needs `tz.local`.
      if (bills.isNotEmpty ||
          store.reviewNotify ||
          store.loans.any((l) => !l.settled && l.remindAt > 0)) {
        await _ensureTz();
      }
      final wanted = <int>{};
      final scheduled = <int>{};
      for (final l in store.loans) {
        final id = idFor(l.id);
        final active = !l.settled && l.remindAt > 0;
        if (active) {
          final when =
              tz.TZDateTime.fromMillisecondsSinceEpoch(tz.local, l.remindAt);
          if (when.isAfter(tz.TZDateTime.now(tz.local))) wanted.add(id);
        }
        try {
          await _scheduleOne(store, l);
          if (wanted.contains(id)) scheduled.add(id);
        } catch (_) {
          // Keep the old id in _active (if it was there) so a later
          // refresh still knows the OS may hold this reminder.
          if (_active.contains(id)) scheduled.add(id);
        }
      }
      // Bills stay off every loan's id: the loop above cancels those.
      final taken = {for (final l in store.loans) idFor(l.id)};
      for (final b in bills) {
        final payload = '$_billPayload${b.bill.id}';
        final id = freeId(payload, taken);
        wanted.add(id);
        try {
          await _schedule(
            id: id,
            title: _billTitle(b.bill),
            body: _billBody(store, b.bill),
            when: tz.TZDateTime.fromMillisecondsSinceEpoch(
              tz.local,
              b.at.millisecondsSinceEpoch,
            ),
            details: _billDetails(),
            payload: payload,
          );
          scheduled.add(id);
        } catch (_) {
          if (_active.contains(id)) scheduled.add(id);
        }
      }
      // The next month's review. One id for every month, so that a reminder
      // already in the shade stays there until the next one is due.
      if (store.reviewNotify) {
        final notice = nextReviewNotice(
          now,
          appCalendar.isBs && !appCalendar.supports(now)
              ? const GregorianCalendarSystem()
              : appCalendar,
        );
        final id = freeId(_reviewPayload, taken);
        wanted.add(id);
        try {
          await _schedule(
            id: id,
            title: 'Your ${appMonthName(notice.month)} review is ready',
            body: '',
            when: tz.TZDateTime.fromMillisecondsSinceEpoch(
              tz.local,
              notice.at.millisecondsSinceEpoch,
            ),
            details: _reviewDetails(),
            payload: '$_reviewPayload${isoDay(notice.month)}',
          );
          scheduled.add(id);
        } catch (_) {
          if (_active.contains(id)) scheduled.add(id);
        }
      }
      // Cancel only ids no longer wanted — never a blanket cancelAll.
      for (final id in _active.difference(wanted)) {
        try {
          await _plugin.cancel(id: id);
        } catch (_) {}
      }
      _active
        ..clear()
        ..addAll(scheduled);
    } catch (_) {}
  }
}
