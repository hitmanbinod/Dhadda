import 'package:expense/models.dart';
import 'package:expense/sync/app_notice.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/sms_parse.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Msg = ({SmsReading reading, String sender, String body, int dateMs});

final _t0 = DateTime(2026, 12, 20, 10).millisecondsSinceEpoch;
const _min = 60000;
const _hour = 60 * _min;

Msg msg(String body, {String sender = 'NABIL', int at = 0}) => (
      reading: readSms(
          id: '$sender$at', sender: sender, body: body, dateMs: _t0 + at),
      sender: sender,
      body: body,
      dateMs: _t0 + at,
    );

CaptureSorted sort(
  List<Msg> messages, {
  Iterable<CaptureRecord> known = const [],
  Iterable<Txn> entries = const [],
  List<String> mine = const [],
  List<String> notMine = const [],
  bool Function(SmsCandidate)? trusted,
}) =>
    sortCaptures(
      messages: messages,
      known: known,
      entries: entries,
      mine: mine,
      notMine: notMine,
      trusted: trusted ?? (_) => false,
    );

Txn entry(double amount, {String id = 't1', int at = 0, String type = 'expense'}) =>
    Txn(
        id: id,
        type: type,
        amount: amount,
        categoryId: 'other',
        date: _t0 + at);

String pay(int amount, [String ref = '']) =>
    'NPR $amount debited from A/C ##1234${ref.isEmpty ? '' : ' Ref: $ref'}';

CaptureRecord added(CaptureRow r, [String txnId = 't1']) =>
    r.record.copyWith(status: 'added', txnId: txnId);

Msg app(
  String text, {
  String package = 'com.f1soft.esewa',
  String label = 'eSewa',
  String title = 'Payment',
  int at = 0,
}) {
  final reading = readNotice(
    id: 'n$at',
    package: package,
    label: label,
    title: title,
    text: text,
    dateMs: _t0 + at,
    currency: 'NPR',
  );
  return (
    reading: reading,
    sender: package,
    body: reading.candidate?.body ?? '$title\n$text',
    dateMs: _t0 + at,
  );
}

String qr(int amount) =>
    'Your transaction of Rs. $amount.0 for Fonepay Payment has been '
    'successfully completed.';

const withdraw =
    'Your transaction of Rs. 100.0 for Bank Withdraw has been successfully '
    'completed.';

/// A sum with no sign of which way it went.
Msg unsure({int at = 0, int amount = 50}) =>
    app('NPR $amount', package: 'x.pay', label: 'Pay', title: 'Info', at: at);

CaptureSorted answered(
  List<Msg> messages,
  Map<String, bool?> ways, {
  Iterable<CaptureRecord> known = const [],
}) =>
    sortCaptures(
      messages: messages,
      known: known,
      entries: const [],
      mine: const [],
      notMine: const [],
      ways: ways,
    );

void appTests() {
  test('an app payment is never trusted', () {
    final s = sort([app(qr(90))], trusted: (_) => true);
    expect(s.ready.single.trusted, isFalse);
    expect(s.waiting(true), 1);
    expect(s.ready.single.candidate.source, 'eSewa');
  });

  test('the same words an hour apart are two payments', () {
    final s = sort([app(qr(90)), app(qr(90), at: _hour)]);
    expect(s.ready, hasLength(2));
    expect(s.ready.first.record.textKey, isNot(s.ready.last.record.textKey));
  });

  test('the same words minutes apart are asked', () {
    final s = sort([app(qr(90)), app(qr(90), at: 5 * _min)]);
    expect(s.ready, hasLength(1));
    expect(s.check.single.doubt, Doubt.duplicate);
  });

  test('a record whose notification is gone still has the next one asked', () {
    final record = added(sort([app(qr(90))]).ready.single);
    final s = sort([app(qr(90), at: 3 * _hour)], known: [record]);
    expect(s.check.single.doubt, Doubt.duplicate);
    expect(s.ready, isEmpty);
  });

  test('the SMS wins over the app payment, whatever their times', () {
    final s = sort([
      app(qr(50), at: 0),
      msg(pay(50), at: 3 * _min),
    ], trusted: (_) => true);
    expect(s.ready.single.candidate.source, '');
    expect(s.ready.single.trusted, isTrue);
    expect(s.check.single.candidate.source, 'eSewa');
    expect(s.check.single.doubt, Doubt.duplicate);
  });

  test('a payment naming nobody is not paired with a bank credit', () {
    final s = sort([
      msg('NPR 90 credited to your A/C ##1234'),
      app(qr(90), at: _min),
    ]);
    expect(s.moved, isEmpty);
  });

  test('wallet and bank SMS of one withdrawal make one move', () {
    final s = sort([
      app(withdraw, title: 'Bank Withdraw'),
      msg('NPR 100 credited to your A/C ##1234', at: _min),
    ]);
    expect(s.moved.single.moneyOut!.source, 'eSewa');
    expect(s.moved.single.moneyIn!.source, '');
    expect(moveTitle(s.moved.single), 'eSewa to Bank');
    expect([...s.ready, ...s.check], isEmpty);
  });

  test('a bank app beside the SMS does not stop the pairing', () {
    final s = sort([
      app(withdraw, title: 'Bank Withdraw'),
      msg('NPR 100 credited to your A/C ##1234', at: _min),
      app(
        'NPR 100 credited to your A/C ##1234',
        package: 'np.bank',
        label: 'Test Bank',
        at: 2 * _min,
      ),
    ]);
    expect(s.moved.single.moneyIn!.source, '');
    expect(s.ready, isEmpty);
  });

  test('a withdrawal alone is moved money', () {
    final s = sort([app(withdraw, title: 'Bank Withdraw')]);
    expect(moveTitle(s.moved.single), 'eSewa to Bank');
  });

  test('a payment naming nobody is called after the app', () {
    expect(captureTitle(sort([app(qr(90))]).ready.single), 'eSewa payment');
  });

  test('a left-out notification keeps the app name', () {
    final s = sort([app('Get NPR 100 cashback up to NPR 500')]);
    expect(s.leftOut.single.source, 'eSewa');
  });

  group('spent or received', () {
    test('asked first, with no duplicate test yet', () {
      final s = sort([msg(pay(50)), unsure(at: _min)]);
      final row = s.check.single;
      expect(row.askWay, isTrue);
      expect(row.doubt, isNull);
      expect(row.trusted, isFalse);
    });

    test('the answer sets the direction and the record follows', () {
      final id = sort([unsure()]).check.single.record.id;
      final got = answered([unsure()], {id: true}).ready.single;
      expect(got.askWay, isFalse);
      expect(got.candidate.isIncome, isTrue);
      expect(got.record.isIncome, isTrue);
      expect(got.record.id, id);
      final spent = answered([unsure()], {id: false}).ready.single;
      expect(spent.record.isIncome, isFalse);
    });

    test('Not sure is left out', () {
      final id = sort([unsure()]).check.single.record.id;
      final s = answered([unsure()], {id: null});
      expect([...s.ready, ...s.check], isEmpty);
      expect(s.skipped.single.record.id, id);
    });

    test('an answered one goes through the usual checks', () {
      final m = unsure(at: _min);
      final id = sort([m]).check.single.record.id;
      final s = answered([msg(pay(50)), m], {id: false});
      expect(s.ready, hasLength(1));
      expect(s.check.single.doubt, Doubt.duplicate);
    });

    test('handled ones do not return', () {
      final row = sort([unsure()]).check.single;
      final s = sort([unsure()], known: [added(row)]);
      expect([...s.ready, ...s.check, ...s.skipped], isEmpty);
    });
  });
}

void main() {
  group('app payments', appTests);

  test('record codes and json', () {
    final r = sort([msg(pay(50, 'AB1234'))]).ready.single.record;
    expect(r.id, hasLength(32));
    expect(r.textKey, hasLength(32));
    expect(r.refKey, hasLength(32));
    expect(r.amount, 50);
    expect(r.txnId, '');
    expect(CaptureRecord.fromJson(r.toJson()), r);
    expect(r.toJson().values.join(), isNot(contains('debited')));
    expect(CaptureRecord.fromJson(const {}).amount, 0);
    // Same second, same message.
    expect(sort([msg(pay(50, 'AB1234'), at: 400)]).ready.single.record.id, r.id);
  });

  test('two Rs 50 payments with different references are both ready', () {
    final s = sort([msg(pay(50, 'AB1111')), msg(pay(50, 'AB2222'), at: _min)]);
    expect(s.ready, hasLength(2));
    expect(s.check, isEmpty);
  });

  test('the same reference is dropped', () {
    final first = msg(pay(50, 'AB1111'));
    final again = msg('Rs 50 paid. Ref: AB1111', sender: 'OTHER', at: _min);
    expect(sort([again, first]).ready.single.candidate.sender, 'NABIL');
    final record = added(sort([first]).ready.single);
    final s = sort([again], known: [record]);
    expect([...s.ready, ...s.check], isEmpty);
  });

  test('a known message is dropped, a held one returns untrusted', () {
    final m = msg(pay(50, 'AB1111'));
    final row = sort([m], trusted: (_) => true).ready.single;
    expect(row.trusted, isTrue);
    expect(sort([m], known: [added(row)]).ready, isEmpty);
    final held = sort([m],
        known: [row.record.copyWith(status: 'held')], trusted: (_) => true);
    expect(held.ready.single.trusted, isFalse);
    expect(held.waiting(true), 1);
  });

  test('a deleted entry still blocks', () {
    final m = msg(pay(50));
    final record = added(sort([m]).ready.single, 'gone');
    expect(sort([m], known: [record]).ready, isEmpty);
    final later = sort([msg(pay(50), sender: 'OTHER', at: _hour)],
        known: [record]);
    expect(later.check.single.doubt, Doubt.duplicate);
  });

  test('a payment that names nobody is called by its bank', () {
    for (final (sender, title) in [
      ('SBL_Alert', 'Siddhartha Bank'),
      ('NMB_ALERT', 'NMB'),
      ('NIC ASIA', 'NIC ASIA'),
      ('Alert', 'Alert'),
      ('1415', '1415'),
    ]) {
      expect(senderTitle(sender), title);
    }
    final row = sort([msg(pay(2500), sender: 'SBL_Alert')]).ready.single;
    expect(captureTitle(row), 'Siddhartha Bank');
  });

  group('left out by the owner', () {
    CaptureRecord skip(CaptureRow r) => r.record.copyWith(status: 'skipped');

    test('offered apart; added and moved stay hidden', () {
      final m = msg(pay(50));
      final row = sort([m]).ready.single;
      final s = sort([m], known: [skip(row)], trusted: (_) => true);
      expect(s.skipped.single.record.id, row.record.id);
      expect(s.skipped.single.trusted, isFalse);
      expect(s.skipped.single.doubt, isNull);
      expect([...s.ready, ...s.check], isEmpty);
      for (final status in ['added', 'moved']) {
        final hidden = sort([m],
            known: [row.record.copyWith(status: status, txnId: 't1')]);
        expect(hidden.skipped, isEmpty, reason: status);
      }
    });

    test('others are sorted as before: a look-alike is still doubted', () {
      final m = msg(pay(50));
      final record = skip(sort([m]).ready.single);
      final s = sort([m, msg(pay(50), sender: 'OTHER', at: _hour)],
          known: [record]);
      expect(s.check.single.doubt, Doubt.duplicate);
      expect(s.skipped, hasLength(1));
    });

    test('still says so when its twin made an entry, not when it did not', () {
      final a = msg(pay(50)), b = msg(pay(50), at: _min);
      final s = sort([a, b]);
      final first = s.ready.single, twin = s.check.single;
      expect(
          sort([a, b], known: [added(first), skip(twin)]).skipped.single.doubt,
          Doubt.duplicate);
      final both = sort([a, b], known: [skip(first), skip(twin)]).skipped;
      expect(both.map((r) => r.doubt), [null, null]);
      expect(
          sort([a], known: [skip(first)], entries: [entry(50)])
              .skipped
              .single
              .doubt,
          Doubt.duplicate);
    });

    test('a left out charge is offered; a held one still comes up', () {
      final m = msg('NPR 500.00 withdrawn from ATM, A/C ##1234. Charge NPR 10');
      final first = sort([m]);
      final charge = first.ready.single;
      final moved = first.moved.single.records.single;
      final left = sort([m],
          known: [moved.copyWith(status: 'moved'), skip(charge)]);
      expect(left.skipped.single.record.id, charge.record.id);
      expect(left.ready, isEmpty);
      final held = sort([m], known: [
        moved.copyWith(status: 'skipped'),
        charge.record.copyWith(status: 'held'),
      ]);
      expect(held.ready.single.record.id, charge.record.id);
    });

    test('not once the same payment made an entry', () {
      final m = msg(pay(50, 'AB1111'));
      final row = sort([m]).ready.single;
      final other = sort([msg('Rs 50 paid. Ref: AB1111', sender: 'OTHER')])
          .ready
          .single;
      expect(sort([m], known: [skip(row), added(other)]).skipped, isEmpty);
    });

    test('money in is named after the sender alone', () {
      final row = sort([
        msg('A/C ##1234 credited with NPR 500.00 from Sita. Remarks: lunch'),
      ]).ready.single;
      expect(captureTitle(row), 'Sita');
    });
  });

  group('look-alikes', () {
    test('typed entry within a day', () {
      final s = sort([msg(pay(500))], entries: [entry(500, at: -20 * _hour)]);
      expect(s.check.single.doubt, Doubt.duplicate);
      expect(sort([msg(pay(500))], entries: [entry(500, at: -25 * _hour)]).ready,
          hasLength(1));
      expect(
          sort([msg(pay(500))], entries: [entry(500, type: 'income')]).ready,
          hasLength(1));
    });

    test('an entry linked to a record is compared through the record', () {
      final first = sort([msg(pay(500, 'AB1111'))]).ready.single;
      final s = sort([msg(pay(500, 'AB2222'), at: _hour)],
          known: [added(first)], entries: [entry(500)]);
      expect(s.ready, hasLength(1));
    });

    test('same sender without references only within 10 minutes', () {
      final a = msg(pay(50));
      final soon = msg('Rs 50 paid to TEA SHOP', at: 5 * _min);
      final later = msg('Rs 50 paid to TEA SHOP', at: _hour);
      expect(sort([a, soon]).check.single.doubt, Doubt.duplicate);
      expect(sort([a, later]).ready, hasLength(2));
      // Still true on a rescan, while the first message is in the inbox.
      final record = added(sort([a]).ready.single);
      expect(sort([a, later], known: [record]).ready, hasLength(1));
    });

    test('the same text again', () {
      final s = sort([msg(pay(50)), msg(pay(50), at: 5 * 24 * _hour)]);
      expect(s.check.single.doubt, Doubt.duplicate);
    });

    test('another sender within a day', () {
      final s = sort([msg(pay(50)), msg('Rs 50 paid', sender: 'B', at: _hour)]);
      expect(s.check.single.doubt, Doubt.duplicate);
    });
  });

  test('refunds and unclear go to check', () {
    final s = sort([
      msg('NPR 70 refunded to your account'),
      msg('Fund transfer of NPR 80 on your account', at: _min),
    ]);
    expect(s.check.map((r) => r.doubt), [Doubt.refund, Doubt.unclear]);
  });

  group('own money', () {
    const load = 'NPR 1,000 withdrawn from A/C ##1234 Remarks: ESEWA LOAD';
    const loadTo = 'NPR 1,000 withdrawn from A/C ##1234 '
        'Remarks: ESEWA LOAD/98XXXX0001';
    const loaded = 'NPR 1,000 has been loaded to your eSewa wallet';

    test('cash is moved', () {
      final s = sort([msg('NPR 500 withdrawn from ATM')]);
      expect(s.moved.single.moneyOut!.amount, 500);
      expect(s.moved.single.records, hasLength(1));
    });

    test('a saved number is moved', () {
      final s = sort([msg(loadTo)], mine: ['9800000001']);
      expect(s.moved.single.moneyOut, isNotNull);
    });

    test('an unknown number or no number asks', () {
      expect(sort([msg(loadTo)]).check.single.askOwner, isTrue);
      expect(sort([msg(load)]).check.single.askOwner, isTrue);
    });

    test('not mine is ready, unless mine matches it too', () {
      expect(sort([msg(loadTo)], notMine: ['9800000001']).ready, hasLength(1));
      expect(
          sort([msg(loadTo)], mine: ['9800000001'], notMine: ['9800000001'])
              .moved,
          hasLength(1));
    });

    test('an answer settles a message that names no number', () {
      final id = sort([msg(load)]).check.single.record.id;
      expect(
          sortCaptures(
            messages: [msg(load)],
            known: const [],
            entries: const [],
            mine: const [],
            notMine: const [],
            answers: {id: true},
          ).moved,
          hasLength(1));
      expect(
          sortCaptures(
            messages: [msg(load)],
            known: const [],
            entries: const [],
            mine: const [],
            notMine: const [],
            answers: {id: false},
          ).ready,
          hasLength(1));
    });

    test('paying after a load of the same sum is not a repeat', () {
      final record = sort([msg(loadTo)], mine: ['9800000001'])
          .moved
          .single
          .records
          .single
          .copyWith(status: 'moved');
      final s = sort([msg('NPR 1,000 paid to TEA SHOP', sender: 'eSewa', at: _hour)],
          known: [record]);
      expect(s.ready, hasLength(1));
    });

    test('a pair is one row', () {
      final s = sort([msg(load), msg(loaded, sender: 'eSewa', at: _min)]);
      expect(s.moved.single.moneyOut!.sender, 'NABIL');
      expect(s.moved.single.moneyIn!.sender, 'eSewa');
      expect(s.moved.single.records, hasLength(2));
      expect(s.ready, isEmpty);
      expect(s.check, isEmpty);
    });

    test('a pair with a plain credit, and with the charge', () {
      final s = sort([
        msg('NPR 1,010 debited from A/C ##1234. Fund transfer. Charge NPR 10'),
        msg('A/C ##77 credited by NPR 1,000', sender: 'GLOBAL', at: _min),
      ]);
      expect(s.moved.single.moneyIn, isNotNull);
      expect(s.ready.single.candidate.amount, 10);
    });

    test('no pair: too late, ambiguous, notMine, merchant, amount alone', () {
      expect(
          sort([msg(load), msg(loaded, sender: 'eSewa', at: 3 * _hour)]).moved,
          isEmpty);
      expect(
          sort([
            msg(load),
            msg(loaded, sender: 'eSewa', at: _min),
            msg('NPR 1,000 loaded to your Khalti wallet',
                sender: 'Khalti', at: 2 * _min),
          ]).moved,
          isEmpty);
      expect(
          sort([msg(loadTo), msg(loaded, sender: 'eSewa', at: _min)],
              notMine: ['9800000001']).moved,
          isEmpty);
      expect(
          sort([
            msg(pay(1000)),
            msg('A/C ##77 credited by NPR 1,000', sender: 'B', at: _min),
          ]).moved,
          isEmpty);
      expect(
          sort([
            msg('NPR 1,000 paid to TEA SHOP'),
            msg(loaded, sender: 'eSewa', at: _min),
          ]).moved,
          isEmpty);
    });

    test('same bank pairs only across different accounts', () {
      const out = 'NPR 900 debited from A/C ##1111. Fund transfer';
      expect(
          sort([
            msg(out),
            msg('NPR 900 credited to A/C ##2222. Fund transfer', at: _min),
          ]).moved.single.records,
          hasLength(2));
      expect(
          sort([
            msg(out),
            msg('NPR 900 credited to A/C ##1111. Fund transfer', at: _min),
          ]).moved,
          isEmpty);
    });

    test('masked numbers', () {
      expect(sameNumber('98XXXX0001', '9800000001'), isTrue);
      expect(sameNumber('###1234', '0012 3456 1234'), isTrue);
      expect(sameNumber('98*****001', '9800000001'), isTrue);
      expect(sameNumber('******1234', '1235'), isFalse);
      expect(sameNumber('*******001', '9800000001'), isFalse);
      expect(sameNumber('98******01', '9800000001'), isFalse);
      expect(sameNumber('98********', '9800000001'), isFalse);
      expect(sameNumber('97****0001', '9800000001'), isFalse);
      expect(sameNumber('', ''), isFalse);
    });
  });

  group('charge row', () {
    const body = 'NPR 1,000 debited from A/C ##1234. Charge: NPR 10. Ref: AB99';

    test('payment plus its charge', () {
      final s = sort([msg(body)]);
      expect(s.ready, hasLength(2));
      final fee = s.ready.last;
      expect(fee.isCharge, isTrue);
      expect(fee.candidate.amount, 10);
      expect(fee.candidate.note, kBankCharge);
      expect(fee.candidate.isIncome, isFalse);
      expect(fee.record.id, isNot(s.ready.first.record.id));
      expect(fee.record.refKey, '');
    });

    test('saved records are not offered again, a held charge returns', () {
      final s = sort([msg(body)]);
      final main = added(s.ready.first);
      final fee = added(s.ready.last, 't2');
      expect(sort([msg(body)], known: [main, fee]).ready, isEmpty);
      final again = sort([msg(body)],
          known: [main, s.ready.last.record.copyWith(status: 'held')]);
      expect(again.ready.single.isCharge, isTrue);
    });

    test('a charge does not make a later payment look double', () {
      final s = sort([msg(body)]);
      final later = sort([msg(pay(10), sender: 'B', at: _hour)],
          known: [added(s.ready.last, 't2')], entries: [entry(10, id: 't2')]);
      expect(later.ready, hasLength(1));
    });

    test('a doubtful payment holds its charge too', () {
      final s = sort([msg(body)], entries: [entry(1000)]);
      expect(s.check, hasLength(2));
    });
  });

  test('left out rows and waiting', () {
    final s = sort([
      msg('Payment of Rs 750 failed.'),
      msg('Lunch tomorrow?', at: _min),
      msg(pay(50, 'AB1111'), at: 2 * _min),
      msg('NPR 70 refunded', at: 3 * _min),
    ]);
    expect(s.leftOut.single.reason, LeftOut.failed);
    expect(s.leftOut.single.sender, 'NABIL');
    expect(s.waiting(false), 1);
    expect(s.waiting(true), 2);
  });
}
