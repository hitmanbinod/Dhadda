// Phase 7: reminder scheduling integration (store -> Reminders ->
// notification plugin channel, mocked) + timezone data the app relies on.
// Synthetic loans and bills only. Actual OS delivery stays a manual procedure
// (documented in docs/TESTING.md).
import 'dart:io';

import 'package:expense/format.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/reminders.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Fake Android notification backend: records scheduling decisions instead
/// of touching the OS. Unit tests have no plugin registrant, and the real
/// method-channel implementation can't run here.
class FakeAndroidNotifications extends AndroidFlutterLocalNotificationsPlugin
    with MockPlatformInterfaceMixin {
  final scheduled = <Map<String, Object?>>[];
  final cancelledIds = <int>[];
  var cancelAllCount = 0;
  var exactAllowed = true;
  var exactAccessRequests = 0;
  var permissionRequests = 0;
  var pending = <PendingNotificationRequest>[];
  NotificationAppLaunchDetails? launch;

  void reset() {
    scheduled.clear();
    cancelledIds.clear();
    cancelAllCount = 0;
    exactAllowed = true;
    exactAccessRequests = 0;
    permissionRequests = 0;
    pending = [];
    launch = null;
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      pending;

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => launch;

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAllowed;

  @override
  Future<bool?> requestExactAlarmsPermission() async {
    exactAccessRequests++;
    return exactAllowed;
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
    AndroidNotificationDetails? notificationDetails,
    AndroidScheduleMode scheduleMode = AndroidScheduleMode.exact,
  }) async {
    scheduled.add({
      'id': id,
      'title': title,
      'body': body,
      'scheduledDate': scheduledDate,
      'mode': scheduleMode,
      'visibility': notificationDetails?.visibility,
      'importance': notificationDetails?.importance,
      'channel': notificationDetails?.channelId,
      'payload': payload,
    });
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
  }

  @override
  Future<bool?> requestNotificationsPermission() async {
    permissionRequests++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final fake = FakeAndroidNotifications();
  FlutterLocalNotificationsPlatform.instance = fake;

  // The facade dispatches on defaultTargetPlatform: force the Android
  // branch (host is Windows) so calls reach the mocked channel.
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  const pluginCh = MethodChannel('dexterous.com/flutter/local_notifications');
  const tzCh = MethodChannel('flutter_timezone');

  // The facade's initialize() still goes through the base method channel
  // (unit tests have no registrant for it); the tz channel mock makes
  // timezone resolution deterministic.
  setUp(() {
    fake.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tzCh, (call) async {
          if (call.method == 'getLocalTimezone') return 'UTC';
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginCh, (call) async {
          // initialize() requires a real bool (null throws inside the
          // facade and would silently cancel the whole refresh).
          if (call.method == 'initialize') return true;
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginCh, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tzCh, null);
  });

  Future<ExpenseStore> loanStore() async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    return s;
  }

  List<Map<String, Object?>> scheduled() => fake.scheduled;

  test('the first refresh cancels reminders an earlier run left', () async {
    fake.pending = [const PendingNotificationRequest(4242, null, null, null)];
    await Reminders.refresh(await loanStore());
    expect(fake.cancelledIds, contains(4242));
  });

  test('idFor is stable and a valid positive Android id', () {
    expect(Reminders.idFor('abc'), Reminders.idFor('abc'));
    expect(Reminders.idFor('abc'), greaterThan(0));
    expect(Reminders.idFor(''), greaterThan(0));
  });

  test('future reminder schedules with person + id', () async {
    final s = await loanStore();
    await s.addLoan(person: 'Asha', amount: 5000, date: DateTime(2026, 1, 1));
    final id = s.loans.single.id;
    await s.setReminderAt(id, DateTime.now().add(const Duration(days: 2)));
    await Reminders.refresh(s);
    final zoned = scheduled();
    expect(zoned, hasLength(1));
    expect(zoned.single['id'], Reminders.idFor(id));
    expect(zoned.single['title'], 'Ask for money');
    expect('${zoned.single['body']}', contains('Asha'));
  });

  test('reminder bodies are private so the lock screen does not leak them', () async {
    // The body carries an amount and a counterparty name ("Asha still owes
    // you Rs 5,000"). Importance.max plus no visibility setting meant Android
    // rendered it on the lock screen -- the place a phone is most likely to be
    // photographed or shoulder-surfed. NotificationVisibility.private redacts
    // it there while still showing it once the device is unlocked.
    final s = await loanStore();
    await s.addLoan(person: 'Asha', amount: 5000, date: DateTime(2026, 1, 1));
    await s.setReminderAt(
      s.loans.single.id,
      DateTime.now().add(const Duration(days: 2)),
    );
    await Reminders.refresh(s);

    final entry = scheduled().single;
    // Precondition: the body really does carry the sensitive parts.
    expect('${entry['body']}', contains('Asha'));
    expect('${entry['body']}', contains('5,000'));

    expect(
      entry['visibility'],
      NotificationVisibility.private,
      reason: 'amount + counterparty must not render on the lock screen',
    );
  });

  test('borrowed reminder uses return wording', () async {
    final s = await loanStore();
    await s.addBorrow(
      person: 'Bikash',
      amount: 3000,
      date: DateTime(2026, 1, 1),
    );
    await s.setReminderAt(
      s.loans.single.id,
      DateTime.now().add(const Duration(days: 2)),
    );
    await Reminders.refresh(s);
    expect(scheduled().single['title'], 'Return money');
  });

  test('past, settled, and disabled reminders cancel instead', () async {
    final s = await loanStore();
    await s.addLoan(person: 'Past', amount: 100, date: DateTime(2026, 1, 1));
    final pastId = s.loans.single.id;
    await s.setReminderAt(
      pastId,
      DateTime.now().subtract(const Duration(days: 1)),
    );
    await s.addLoan(person: 'Settled', amount: 100, date: DateTime(2026, 1, 1));
    final settled = s.loans.last;
    await s.addRepayment(settled.id, 100, DateTime(2026, 1, 2), 'done');
    await Reminders.refresh(s);
    // Nothing scheduled; stale entries cancelled per id (refresh no
    // longer blanket-cancelAll()s: a partial failure must not wipe
    // unrelated reminders).
    expect(scheduled(), isEmpty);
    expect(fake.cancelAllCount, 0);
    expect(
      fake.cancelledIds,
      containsAll([Reminders.idFor(pastId), Reminders.idFor(settled.id)]),
    );
  });

  test('repayment changes the rescheduled amount', () async {
    final s = await loanStore();
    await s.addLoan(person: 'Asha', amount: 5000, date: DateTime(2026, 1, 1));
    final id = s.loans.single.id;
    await s.setReminderAt(id, DateTime.now().add(const Duration(days: 2)));
    await Reminders.refresh(s);
    final first = '${scheduled().single['body']}';
    await s.addRepayment(id, 2000, DateTime(2026, 1, 2), 'part');
    fake.reset();
    await Reminders.refresh(s);
    final second = '${scheduled().single['body']}';
    expect(second == first, isFalse); // pending dropped 5000 -> 3000
    expect(second, contains('Asha'));
  });

  test('exact mode used when exact-alarm access granted', () async {
    fake.exactAllowed = true;
    final s = await loanStore();
    await s.addLoan(person: 'Asha', amount: 5000, date: DateTime(2026, 1, 1));
    await s.setReminderAt(
      s.loans.single.id,
      DateTime.now().add(const Duration(days: 2)),
    );
    await Reminders.refresh(s);
    expect(scheduled(), hasLength(1));
    expect(scheduled().single['mode'], AndroidScheduleMode.exactAllowWhileIdle);
  });

  test(
    'denied exact-alarm access falls back to inexact, kept reminder',
    () async {
      fake.exactAllowed = false;
      final s = await loanStore();
      await s.addLoan(person: 'Asha', amount: 5000, date: DateTime(2026, 1, 1));
      await s.setReminderAt(
        s.loans.single.id,
        DateTime.now().add(const Duration(days: 2)),
      );
      await Reminders.refresh(s); // must not throw
      expect(scheduled(), hasLength(1));
      expect(
        scheduled().single['mode'],
        AndroidScheduleMode.inexactAllowWhileIdle,
      );
      expect('${scheduled().single['body']}', contains('Asha'));
    },
  );

  test('exact-alarm access helpers never throw and report state', () async {
    fake.exactAllowed = true;
    expect(await Reminders.canUseExactAlarms(), isTrue);
    fake.exactAllowed = false;
    expect(await Reminders.canUseExactAlarms(), isFalse);
    await Reminders.requestExactAlarmAccess(); // must not throw
    expect(fake.exactAccessRequests, 1);
  });

  test('plugin failure never escapes refresh', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pluginCh, (call) async {
          throw PlatformException(code: 'DOWN');
        });
    final s = await loanStore();
    await s.addLoan(person: 'A', amount: 1, date: DateTime(2026, 1, 1));
    await Reminders.refresh(s); // must not throw
  });

  test('timezone data: Kathmandu, UTC, and a DST zone', () {
    tzdata.initializeTimeZones();
    int offsetMs(tz.Location loc, int year, int month) => loc
        .timeZone(DateTime.utc(year, month).millisecondsSinceEpoch)
        .offset
        .inMilliseconds;
    final ktm = tz.getLocation('Asia/Kathmandu');
    // Nepal is UTC+5:45 year-round (no DST).
    expect(offsetMs(ktm, 2026, 1), (5 * 3600 + 45 * 60) * 1000);
    expect(offsetMs(ktm, 2026, 7), (5 * 3600 + 45 * 60) * 1000);
    expect(offsetMs(tz.getLocation('Etc/UTC'), 2026, 1), 0);
    final ny = tz.getLocation('America/New_York');
    expect(offsetMs(ny, 2026, 1), -5 * 3600 * 1000); // EST
    expect(offsetMs(ny, 2026, 7), -4 * 3600 * 1000); // EDT
  });

  // ---------- bills ----------

  Future<String> addBill(
    ExpenseStore s, {
    String name = 'Internet',
    int remindDays = 1,
  }) async => (await s.addBill(
    name: name,
    amount: 1500,
    categoryId: 'bills',
    mode: 'bank',
    accountId: 'acct_bank',
    remindDays: remindDays,
    anchor: isoDay(DateTime.now().add(const Duration(days: 20))),
  ))!;

  List<Map<String, Object?>> billsScheduled() =>
      scheduled().where((e) => e['channel'] == 'bill_reminders').toList();

  int billIdOf(String id) => Reminders.idFor('bill:$id');

  group('nextBillReminder', () {
    Bill bill({
      String anchor = '2026-09-15',
      String repeat = 'month',
      String cal = 'ad',
      int remindDays = 1,
      bool active = true,
      List<String> skips = const [],
    }) => Bill(
      id: 'b',
      name: 'Internet',
      amount: 1500,
      categoryId: 'bills',
      anchor: anchor,
      repeat: repeat,
      cal: cal,
      remindDays: remindDays,
      active: active,
      skips: skips,
    );
    final now = DateTime(2026, 9, 10, 12);

    test('picks the next unpaid due, at the reminder time', () {
      final next = nextBillReminder(bill(), const [], now: now)!;
      expect(next.due, DateTime(2026, 9, 15));
      expect(next.at, DateTime(2026, 9, 14, 9));
    });

    test('a passed moment moves to the next cycle', () {
      final next = nextBillReminder(
        bill(),
        const [],
        now: DateTime(2026, 9, 14, 9),
      )!;
      expect(next.due, DateTime(2026, 10, 15));
      final sameDay = nextBillReminder(
        bill(remindDays: 0),
        const [],
        now: DateTime(2026, 9, 15, 8),
      )!;
      expect(sameDay.at, DateTime(2026, 9, 15, 9));
    });

    test('paid and skipped cycles are passed over', () {
      final paid = Txn(
        id: 't',
        type: 'expense',
        amount: 1500,
        categoryId: 'bills',
        date: DateTime(2026, 9, 1).millisecondsSinceEpoch,
        billId: 'b',
        billDue: '2026-09-15',
      );
      expect(
        nextBillReminder(bill(), [paid], now: now)!.due,
        DateTime(2026, 10, 15),
      );
      expect(
        nextBillReminder(
          bill(skips: ['2026-09-15']),
          const [],
          now: now,
        )!.due,
        DateTime(2026, 10, 15),
      );
    });

    test('off, inactive, and a past one-off give none', () {
      expect(nextBillReminder(bill(remindDays: -1), [], now: now), isNull);
      expect(nextBillReminder(bill(active: false), [], now: now), isNull);
      expect(
        nextBillReminder(
          bill(repeat: 'once', anchor: '2026-09-01'),
          [],
          now: now,
        ),
        isNull,
      );
    });

    test('a BS bill reminds before its BS day', () {
      final b = bill(cal: 'bs', anchor: '2083-06-01');
      final next = nextBillReminder(b, const [], now: now)!;
      expect(next.due, billOccurrences(b, now, DateTime(2026, 12, 31)).first);
      expect(
        next.at,
        DateTime(next.due.year, next.due.month, next.due.day - 1, 9),
      );
    });
  });

  test('a bill schedules on its own private channel with a payload', () async {
    final s = await loanStore();
    final id = await addBill(s);
    await Reminders.refresh(s);
    final e = billsScheduled().single;
    expect(e['id'], billIdOf(id));
    expect(e['title'], 'Internet due tomorrow');
    expect(e['body'], '${money(1500)} · ${s.accountName('acct_bank')}');
    expect(e['payload'], 'bill:$id');
    expect(e['visibility'], NotificationVisibility.private);
    expect(e['importance'], Importance.max);
  });

  test('titles name each lead time', () async {
    final s = await loanStore();
    for (final days in [0, 1, 3, 7]) {
      await addBill(s, name: 'B$days', remindDays: days);
    }
    await Reminders.refresh(s);
    expect(billsScheduled().map((e) => e['title']).toSet(), {
      'B0 due today',
      'B1 due tomorrow',
      'B3 due in 3 days',
      'B7 due in 1 week',
    });
  });

  test('hidden amounts leave only the payment method in the body', () async {
    final s = await loanStore();
    await addBill(s);
    await s.setHideBalance(true);
    await Reminders.refresh(s);
    expect(billsScheduled().single['body'], s.accountName('acct_bank'));
  });

  test('bill changes fire the hook, including the hide-amounts eye', () async {
    final s = await loanStore();
    var fired = 0;
    s.onBillsChanged = () => fired++;
    await addBill(s);
    await s.setHideBalance(true);
    expect(fired, 2);
  });

  test('a deleted bill is cancelled and loan reminders stay', () async {
    final s = await loanStore();
    await s.addLoan(person: 'Asha', amount: 5000, date: DateTime(2026, 1, 1));
    final loanId = s.loans.single.id;
    await s.setReminderAt(loanId, DateTime.now().add(const Duration(days: 2)));
    final id = await addBill(s);
    await Reminders.refresh(s);
    expect(scheduled(), hasLength(2));
    await s.deleteBill(id);
    fake.reset();
    await Reminders.refresh(s, askPermission: false);
    expect(fake.cancelledIds, contains(billIdOf(id)));
    expect(fake.cancelledIds, isNot(contains(Reminders.idFor(loanId))));
    expect(scheduled().single['id'], Reminders.idFor(loanId));
    expect(scheduled().single['payload'], isNull);
    expect(fake.permissionRequests, 0);
  });

  test('colliding ids step to the next free one', () {
    final taken = <int>{};
    final first = Reminders.freeId('bill:x', taken);
    expect(Reminders.freeId('bill:x', taken), first + 1);
    expect(Reminders.freeId('bill:x', taken), first + 2);
  });

  test('overlapping refreshes end on the latest data', () async {
    final s = await loanStore();
    final id = await addBill(s);
    final first = Reminders.refresh(s);
    await s.deleteBill(id);
    final second = Reminders.refresh(s);
    await Future.wait([first, second]);
    // Whatever the first run scheduled, the second one took back.
    if (billsScheduled().isNotEmpty) {
      expect(fake.cancelledIds, contains(billIdOf(id)));
    }
    fake.reset();
    await Reminders.refresh(s);
    expect(billsScheduled(), isEmpty);
  });

  test('nothing is cancelled before the data has loaded', () async {
    await Reminders.refresh(ExpenseStore());
    expect(fake.cancelledIds, isEmpty);
    expect(scheduled(), isEmpty);
  });

  test('a tap that launched the app asks for its bill, once', () async {
    fake.launch = const NotificationAppLaunchDetails(
      true,
      notificationResponse: NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotification,
        payload: 'bill:abc',
      ),
    );
    await Reminders.checkLaunch();
    expect(Reminders.openBill.value, 'abc');
    Reminders.openBill.value = null;
    await Reminders.checkLaunch();
    expect(Reminders.openBill.value, isNull);
  });

  test('the monthly review schedules the next one, with no amounts', () async {
    final s = await loanStore();
    await Reminders.refresh(s);
    expect(scheduled(), isEmpty);

    await s.setReviewNotify(true);
    fake.reset();
    await Reminders.refresh(s);
    final entry = scheduled().single;
    expect(entry['channel'], 'monthly_review');
    expect('${entry['title']}', endsWith('review is ready'));
    expect(entry['body'], '');
    expect('${entry['payload']}', startsWith('review:'));
    // 9:00 on the phone's clock, whatever zone the plugin is handed.
    final at = DateTime.fromMillisecondsSinceEpoch(
      (entry['scheduledDate']! as tz.TZDateTime).millisecondsSinceEpoch,
    );
    expect((at.day, at.hour, at.isAfter(DateTime.now())), (1, 9, true));

    await s.setReviewNotify(false);
    await Reminders.refresh(s);
    expect(fake.cancelledIds, contains(entry['id']));
  });

  test('manifest keeps the receivers scheduled reminders need', () {
    final xml = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    for (final needed in [
      'android.permission.RECEIVE_BOOT_COMPLETED',
      'flutterlocalnotifications.ScheduledNotificationReceiver"',
      'flutterlocalnotifications.ScheduledNotificationBootReceiver"',
      'android.intent.action.BOOT_COMPLETED',
      'android.intent.action.MY_PACKAGE_REPLACED',
    ]) {
      expect(xml, contains(needed));
    }
  });
}
