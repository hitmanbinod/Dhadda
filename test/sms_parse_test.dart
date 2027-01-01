import 'package:expense/models.dart';
import 'package:expense/sync/category_guess.dart';
import 'package:expense/sync/sms_parse.dart';
import 'package:flutter_test/flutter_test.dart';

String categorizeSms({
  required String merchant,
  required String body,
  required List<Category> candidates,
  bool income = false,
}) => CategoryGuesser(
  categories: candidates,
  rules: const [],
  entries: const [],
).guess(merchant: merchant, note: '', body: body, income: income);

SmsCandidate? parse(String sender, String body) => parseSms(
    id: '1', sender: sender, body: body, dateMs: 1725400000000);

/// Made-up messages in the shapes banks, wallets and others use.
const _probe = [
  ('NABIL_ALERT', 'Dear BINA, your A/C 0012##34 has been debited by NPR 1,200.00 on 25/12/2026 14:02. Remarks: FPQR:BHATBHATENI SUPERMARKET:1234567. Avl Bal NPR 52,300.00. For info call 01-4221718'),
  ('GBIME_ALERT', 'NPR 350.00 has been debited from A/C ***1234 on 2026-12-25 for FonePay QR payment to HIMAL CAFE AND BAKERY. Ref 445566778'),
  ('LAXMI', 'Dear Customer, Your #12345 has been debited by NPR 1,010.00 on 25/12/26. Remarks:ESEWA LOAD/9800000001,99887766'),
  ('NIC-ASIA', 'Dear Customer, NPR 500.00 credited to your A/C XXXX1234 on 25-DEC-2026 (IBFT FROM RAM BAHADUR). Bal: NPR 12,500.00'),
  ('EBL', 'A/c 012XXXX34 is debited by NPR 5,000.00 on 24/12/2026 For: CWDR/123456/ATM KALANKI. Bal: 7,000.00'),
  ('SBL_ALERT', 'AC ###1234, NPR 2,500.00 withdrawn on 23/12/2026 10:15:22 for Fund Trf to SITA SHARMA A/C ##9988 (cIPS). Never Share PIN/OTP'),
  ('Khalti', 'Dear Customer, Rs. 100 has been successfully topped up in 9800000001. Txn ID: AbC123xyz. Rewards: 2 points'),
  ('NTC', 'Dear Customer, your account has been recharged with Rs 100. Your balance is Rs 120. Get 10% bonus on next recharge'),
  ('NCELL', 'You have received a data pack loan of Rs 20. It will be deducted on next recharge.'),
  ('NCELL', 'Congratulations! You have received 500MB bonus. Buy Rs 99 pack now by dialing *17123#'),
  ('DARAZ', 'Your order 12345 worth Rs. 2,300 has been shipped. Pay Rs 2,300 on delivery.'),
  ('NEA', 'Your electricity bill of Rs 1,540 for Mangsir has been generated. Please pay before 15 Poush.'),
  ('PRABHU', 'Dear Customer, your loan EMI of NPR 15,000 is due on 01/01/2027. Maintain sufficient balance.'),
  ('PRABHU', 'NPR 15,000.00 debited from A/C 123XXX789 towards Loan EMI. Avl. Bal NPR 3,200.50'),
  ('KUMARI', 'Your card ending 1234 was used for NPR 899.00 at NETFLIX.COM on 25/12/2026. Avl limit NPR 45,000'),
  ('KUMARI', 'Your card ending 1234 was used for USD 9.99 at NETFLIX.COM on 25/12/2026.'),
  ('SANIMA', 'Interest of NPR 45.20 has been credited to your A/C 12XX34. Tax NPR 2.71 deducted.'),
  ('+9779812345678', 'Dai, I sent Rs 500 to your esewa. Please check'),
  ('MBL_ALERT', 'NPR 200.00 Withdrawn from your A/C 0XXXXX12 on 25/12/2026. Remarks: NTC TOPUP 98XXXXXXXX. Avl Bal: 900'),
  ('NMB', 'Dear Customer, Your transaction of NPR 1,500.00 at DARAZ was declined due to insufficient balance.'),
  ('NMB', 'Your Fund transfer of NPR 1,500.00 to A/C 0011XXXX99 was successful. Charge NPR 8.00. Ref: 88776655'),
  ('eSewa', 'Your eSewa verification code is 482910. Do not share with anyone.'),
  ('NABIL_ALERT', 'Win up to Rs 5000! Customers who paid by card received great gifts. Apply now for a Nabil credit card.'),
  ('SHOP', 'You have won Rs 10,00,000! Claim by paid registration'),
  ('CTZN_ALERT', 'Dear customer, ###1234 is credited by NPR 35,000.00 on 01/12/2026. Remarks: SALARY MANGSIR. Av Bal: 40,000'),
  ('BANK', 'Cheque no 001234 of NPR 20,000.00 has been cleared from your A/C 12XX90.'),
  ('BANK', 'Cheque no 001234 of NPR 20,000.00 has been returned due to insufficient fund.'),
];

void main() {
  test('Nabil-style debit', () {
    final c = parse('NABIL',
        'Rs.1,250.00 debited from A/C XX1234 at BHATBHATENI on 03-Sep-26. Avl bal Rs.45,000');
    expect(c, isNotNull);
    expect(c!.amount, 1250);
    expect(c.isIncome, isFalse);
    expect(c.mode, 'bank');
    expect(c.merchant.toUpperCase(), contains('BHATBHATENI'));
  });

  test('eSewa receive is income + ewallet', () {
    final c = parse(
        'eSewa', 'You have received NPR 2,000.00 from 98XXXXXXXX. Ref: 123.');
    expect(c, isNotNull);
    expect(c!.amount, 2000);
    expect(c.isIncome, isTrue);
    expect(c.mode, 'ewallet');
  });

  test('Khalti payment is expense', () {
    final c = parse('Khalti',
        'Payment of Rs 350 successful to DARAZ. TxnID X. Thank you.');
    expect(c, isNotNull);
    expect(c!.amount, 350);
    expect(c.isIncome, isFalse);
    expect(c.mode, 'ewallet');
  });

  test('NIC Asia credited salary', () {
    final c = parse('NIC-ASIA',
        'Your account has been credited with NPR 85,000.00 towards SALARY.');
    expect(c, isNotNull);
    expect(c!.amount, 85000);
    expect(c.isIncome, isTrue);
  });

  test('ATM withdrawal', () {
    final c = parse('GLOBAL',
        'Rs.10,000 withdrawn from ATM KATHMANDU. Avl Bal 20,000');
    expect(c, isNotNull);
    expect(c!.amount, 10000);
    expect(c.isIncome, isFalse);
  });

  test('non-transaction SMS ignored', () {
    expect(parse('NTC', 'Your balance is Rs.50. Recharge soon.'), isNull);
    expect(parse('Friend', 'Lunch tomorrow?'), isNull);
    expect(parse('BANK', 'OTP is 482910. Do not share.'), isNull);
  });

  test('sender allowlist filters junk', () {
    SmsCandidate? allow(String sender, String body) => parseSms(
        id: '1',
        sender: sender,
        body: body,
        dateMs: 1725400000000,
        allowedSenders: const ['eSewa', 'Nabil']);
    expect(
        allow('eSewa',
            'You have received NPR 500 from 98X.'),
        isNotNull);
    expect(
        allow('NABIL',
            'Rs.500 debited from A/C XX1 at ATM.'),
        isNotNull);
    // Not allow-listed: dropped even if parseable.
    expect(
        allow('PROMO',
            'Rs.500 debited for your recharge.'),
        isNull);
    // Empty list = accept all as before.
    expect(
        parseSms(
            id: '1',
            sender: 'PROMO',
            body: 'Rs.500 debited for recharge.',
            dateMs: 1),
        isNotNull);
  });

  test('auto-categorize maps remarks, custom names win', () {
    final cats = defaultCategories();
    String cat(String merchant, String body) => categorizeSms(
        merchant: merchant, body: body, candidates: cats);
    expect(
        cat('BHATBHATENI', 'Rs.1000 debited at BHATBHATENI'),
        cats
            .firstWhere((c) => c.name == 'Shopping')
            .id);
    expect(cat('', 'Petrol Rs.2000 debited'), 'fuel');
    expect(cat('', 'Salary credited NPR 50000'), 'other');
    expect(cat('Nope', 'nothing matching here Rs.10 debited'),
        'other');
    expect(cat('', ''), 'other');
    expect(categorizeSms(merchant: '', body: '', candidates: []),
        '');
  });

  SmsReading read(String body, {String sender = 'NABIL'}) =>
      readSms(id: '1', sender: sender, body: body, dateMs: 1725400000000);
  SmsCandidate money(String body, {String sender = 'NABIL'}) =>
      read(body, sender: sender).candidate!;
  void leftOut(String body, LeftOut why) {
    final r = read(body);
    expect(r.candidate, isNull, reason: body);
    expect(r.leftOut, why, reason: body);
  }

  group('the six probe messages', () {
    test('one-time code', () {
      leftOut('123456 is your OTP for payment of NPR 500. Do not share it.',
          LeftOut.code);
      leftOut('Your verification code is 4821 for NPR 500.', LeftOut.code);
      leftOut('482913 for your payment of NPR 500. Do not share this OTP.',
          LeftOut.code);
      leftOut('Your code is 4821 to pay Rs 500. Do not share it.',
          LeftOut.code);
    });

    test('failed', () {
      leftOut('Payment of Rs. 750 failed.', LeftOut.failed);
    });

    test('balance written before the debit', () {
      final c = money(
          'Balance NPR 52,300.00. Your A/C ##1234 debited by NPR 1,200.00.');
      expect(c.amount, 1200);
      expect(c.clear, isTrue);
    });

    test('received a payment is income', () {
      final c = money('You have received a payment of Rs 2,000',
          sender: 'eSewa');
      expect(c.isIncome, isTrue);
    });

    test('offer', () {
      leftOut('Get NPR 100 cashback on your next payment', LeftOut.offer);
    });

    test('bare amount', () {
      final c = money('Your account is debited by 500.00');
      expect(c.amount, 500);
      expect(c.isIncome, isFalse);
    });
  });

  group('bank shapes', () {
    test('QR payment with remarks', () {
      final c = money('Dear Customer, your A/C ###1234 is debited by NPR '
          '1,200.00 on 25/12/2026. Remarks: QR Payment to '
          'BHATBHATENI,FPQR123456. Avl Bal: 52,300.00');
      expect(c.amount, 1200);
      expect(c.isIncome, isFalse);
      expect(c.kind, MoneyKind.payment);
      expect(c.merchant, 'Bhatbhateni');
      expect(c.reference, 'FPQR123456');
      expect(c.note, 'QR Payment');
      expect(c.clear, isTrue);
    });

    test('wallet load written as withdrawn', () {
      final c = money('NPR 1,000.00 withdrawn from A/C ##1234 '
          'Remarks:ESEWA LOAD/98XXXX0001,778899 Av Bal: NPR 4,000.00');
      expect(c.amount, 1000);
      expect(c.isIncome, isFalse);
      expect(c.kind, MoneyKind.load);
      expect(c.other, '98****0001');
      expect(c.otherName, 'eSewa');
      expect(c.reference, '778899');
      expect(c.merchant, '');
    });

    test('connectIPS credit', () {
      final c = money('AC ###1234 has been credited by NPR 2,000.00 on '
          '25/12/2026. Remarks: cIPS FROM SITA');
      expect(c.isIncome, isTrue);
      expect(c.kind, MoneyKind.transfer);
      expect(c.merchant, 'Sita');
      expect(c.note, 'cIPS');
    });

    test('ATM and CWDR are cash', () {
      for (final body in [
        'NPR 5,000 withdrawn from ATM on 25/12/2026.',
        'A/C ##1234 debited by NPR 5,000.00 Remarks: CWDR/000111222',
        'Cash withdrawal of Rs 5000 from your account.',
      ]) {
        final c = money(body);
        expect(c.kind, MoneyKind.cash, reason: body);
        expect(c.isIncome, isFalse);
        expect(c.merchant, '');
      }
    });

    test('plain withdrawn is not cash', () {
      expect(money('NPR 500 withdrawn from A/C ##1234').kind,
          MoneyKind.payment);
    });

    test('salary credit', () {
      final c = money(
          'Your A/C ##1234 is credited by NPR 85,000.00. Remarks: SALARY');
      expect(c.isIncome, isTrue);
      expect(c.kind, MoneyKind.payment);
      expect(c.merchant, '');
      expect(c.note, 'SALARY');
    });

    test('IBFT in and out', () {
      final out = money('NPR 3,000 debited from A/C ##1234 Remarks: IBFT to '
          'A/C XXXX9876');
      expect(out.kind, MoneyKind.transfer);
      expect(out.isIncome, isFalse);
      expect(out.other, '****9876');
      expect(out.merchant, '');
      final into = money('NPR 3,000 credited to A/C ##1234 Remarks: IBFT from '
          'A/C XXXX9876');
      expect(into.isIncome, isTrue);
      expect(into.other, '****9876');
    });

    test('charge stated separately', () {
      final c = money('NPR 1,000.00 debited from A/C ##1234. Charge: NPR 10.00. '
          'Remarks: fund transfer');
      expect(c.amount, 1000);
      expect(c.charge, 10);
      expect(c.clear, isTrue);
    });

    test('amount includes the charge', () {
      final c = money('NPR 1,010.00 debited from A/C ##1234 including charge '
          'of NPR 10.00.');
      expect(c.amount, 1010);
      expect(c.charge, 0);
    });

    test('a charge alone is the payment', () {
      final c = money('Annual card fee of NPR 500 debited from A/C ##1234');
      expect(c.amount, 500);
      expect(c.charge, 0);
    });

    test('foreign currency', () {
      leftOut('USD 12.00 debited from your card. Avl Bal NPR 5,000',
          LeftOut.otherCurrency);
      expect(money('USD 10 (NPR 1,350) debited from your account').amount, 1350);
    });

    test('declined, scheduled, request, promo', () {
      leftOut('Your transaction of NPR 500 was declined.', LeftOut.failed);
      leftOut('Insufficient balance for payment of Rs 500.', LeftOut.failed);
      leftOut('NPR 5,000 will be debited from your A/C on 01/01/2027.',
          LeftOut.request);
      leftOut('Ram has requested Rs 500 from you.', LeftOut.request);
      leftOut('Your bill of NPR 900 is due on 01/01/2027.', LeftOut.request);
      leftOut('Win up to Rs 10,000! Apply now.', LeftOut.offer);
    });

    test('a refunded failure is a refund', () {
      final c = money('Transaction failed. NPR 500 has been refunded to your '
          'account.');
      expect(c.kind, MoneyKind.refund);
      expect(c.isIncome, isTrue);
    });

    test('completed cashback is money in', () {
      final c = money('Cashback of NPR 20 credited to your wallet.',
          sender: 'Khalti');
      expect(c.isIncome, isTrue);
      expect(c.amount, 20);
    });

    test('footers do not hide a real payment', () {
      for (final body in [
        'NPR 500 debited from A/C ##1234. Never share your PIN/OTP.',
        'Payment of Rs 500 successful to DARAZ. Do not share your PIN.',
        'NPR 500 debited from A/C ##1234. Thank you, get offers at our app.',
        'NPR 500 debited from A/C ##1234. If failed, contact us.',
      ]) {
        final c = money(body);
        expect(c.amount, 500, reason: body);
        expect(c.isIncome, isFalse, reason: body);
      }
    });

    test('Devanagari digits and rupee sign', () {
      final c = money('रू १,२००.५० debited from A/C ##१२३४');
      expect(c.amount, 1200.50);
    });
  });

  group('details', () {
    test('direction', () {
      expect(
          money('NPR 500 debited from your A/C and credited to HARI').isIncome,
          isFalse);
      expect(money('Payment of NPR 500 made using credit card').isIncome,
          isFalse);
      expect(money('We have received your payment of Rs 500').isIncome,
          isFalse);
      expect(money('HARI has sent you Rs 500', sender: 'eSewa').isIncome,
          isTrue);
    });

    test('undecidable direction or amount is not clear', () {
      expect(money('Fund transfer of NPR 500 on your account').clear, isFalse);
      expect(money('NPR 500 NPR 600 debited').clear, isTrue);
      expect(money('Debited: NPR 500 / debited: NPR 600').clear, isFalse);
    });

    test('references are not dates, phones or accounts', () {
      expect(money('Rs 5 debited. Ref No: 25/12/2026').reference, '');
      expect(money('Rs 5 debited. Remarks: x,9800000001').reference, '');
      expect(money('Rs 5 debited. Txn ID: AB12CD.').reference, 'AB12CD');
      expect(money('Rs 5 debited. Reference Code: 0XY77Z').reference, '0XY77Z');
    });

    test('the bank or an account is never a merchant', () {
      expect(money('Rs 5 debited to your account').merchant, '');
      expect(money('Rs 5 received from Nabil Bank').merchant, '');
      expect(money('Rs 5 paid to 9800000001', sender: 'eSewa').merchant, '');
      expect(money('Rs 5 paid to ABC TRADERS PVT. LTD. on 1/1/2027').merchant,
          'Abc Traders');
    });

    test('load from a wallet to a bank', () {
      final c = money('NPR 500 withdrawn to your bank successfully.',
          sender: 'eSewa');
      expect(c.kind, MoneyKind.load);
      expect(c.isIncome, isFalse);
    });

    test('a limit is not the amount', () {
      final c = money('NPR 500 spent on your credit card. Credit limit NPR 9');
      expect(c.amount, 500);
      expect(c.clear, isTrue);
      expect(c.isIncome, isFalse);
    });

    test('into my own wallet is money out of the bank', () {
      final c = money('NPR 500 transferred to your eSewa wallet.');
      expect(c.isIncome, isFalse);
      expect(c.kind, MoneyKind.load);
      expect(
          money('NPR 500 transferred to your eSewa wallet.', sender: 'eSewa')
              .isIncome,
          isTrue);
      expect(money('Rs 9 paid to your internet provider').isIncome, isFalse);
      expect(money('NPR 500 transferred to your account').isIncome, isTrue);
    });

    test('cash deposit is money in', () {
      expect(money('Cash deposit of NPR 5,000 at branch').isIncome, isTrue);
    });

    test('a code without the word OTP', () {
      leftOut('Use 482913 to confirm your payment of NPR 500.', LeftOut.code);
    });

    test('a web address is not a merchant', () {
      expect(money('NPR 5 debited. Details at www.example.com').merchant, '');
    });

    test('nothing about money', () {
      for (final body in [
        'OTP is 482910. Do not share.',
        'Your balance is Rs.50. Recharge soon.',
        'Total: see you to lunch',
      ]) {
        final r = read(body);
        expect(r.candidate, isNull, reason: body);
        expect(r.leftOut, isNull, reason: body);
      }
    });
  });

  group('unseen shapes', () {
    SmsCandidate m(int i) => money(_probe[i].$2, sender: _probe[i].$1);
    void nothing(int i) {
      final r = read(_probe[i].$2, sender: _probe[i].$1);
      expect(r.candidate, isNull, reason: _probe[i].$2);
      expect(r.leftOut, isNull, reason: _probe[i].$2);
    }

    void left(int i, LeftOut why) {
      final r = read(_probe[i].$2, sender: _probe[i].$1);
      expect(r.candidate, isNull, reason: _probe[i].$2);
      expect(r.leftOut, why, reason: _probe[i].$2);
    }

    void is_(int i, double amount,
        {bool income = false,
        MoneyKind kind = MoneyKind.payment,
        String merchant = '',
        String other = '',
        double charge = 0,
        bool clear = true}) {
      final c = m(i);
      final why = _probe[i].$2;
      expect(c.amount, amount, reason: why);
      expect(c.isIncome, income, reason: why);
      expect(c.kind, kind, reason: why);
      expect(c.merchant, merchant, reason: why);
      expect(c.other, other, reason: why);
      expect(c.charge, charge, reason: why);
      expect(c.clear, clear, reason: why);
    }

    test('payments', () {
      is_(0, 1200, merchant: 'Bhatbhateni Supermarket');
      expect(m(0).reference, '1234567');
      is_(1, 350, merchant: 'Himal Cafe and Bakery');
      is_(2, 1010, kind: MoneyKind.load, other: '9800000001');
      expect(m(2).note, 'ESEWA LOAD');
      is_(3, 500,
          income: true, kind: MoneyKind.transfer, merchant: 'Ram Bahadur');
      is_(4, 5000, kind: MoneyKind.cash);
      expect(m(4).note, 'CWDR/ATM KALANKI');
      is_(5, 2500, kind: MoneyKind.transfer, merchant: 'Sita Sharma');
      is_(6, 100);
      is_(13, 15000);
      is_(14, 899, merchant: 'Netflix.com');
      left(15, LeftOut.otherCurrency);
      is_(16, 45.20, income: true, charge: 2.71);
      is_(17, 500, clear: false, merchant: '');
      is_(18, 200);
      is_(20, 1500, kind: MoneyKind.transfer, charge: 8);
      is_(24, 35000, income: true);
      is_(25, 20000);
    });

    test('left out and ignored', () {
      for (final i in [7, 8, 9, 10]) {
        nothing(i);
      }
      left(11, LeftOut.request);
      left(12, LeftOut.request);
      left(19, LeftOut.failed);
      nothing(21);
      left(22, LeftOut.offer);
      // A shop's offer is nothing at all.
      nothing(23);
      left(26, LeftOut.failed);
    });

    test('a verb in another sentence does not make an offer a payment', () {
      leftOut('You have received 500MB bonus. Buy Rs 99 pack now.',
          LeftOut.offer);
      expect(money('Rs. 500 was paid to TEA SHOP. Win a phone!').amount, 500);
      expect(money('NPR 5 debited from A/c No. 12. Avl. Bal NPR 9').amount, 5);
    });

    test('a telecom sender counts only when allowed', () {
      const body = 'Rs 100 debited from your account.';
      expect(read(body, sender: 'NTC').candidate, isNull);
      expect(
          parseSms(
              id: '1',
              sender: 'Ncell',
              body: body,
              dateMs: 0,
              allowedSenders: const ['Ncell']),
          isNotNull);
      expect(read(body, sender: 'NamastePay').candidate, isNotNull);
    });

    test('Nepal Telecom balance is not income; other short codes wait', () {
      const body = 'Your account has been credited with Rs 19.61.';
      expect(read(body, sender: '1415').candidate, isNull);
      expect(read(body, sender: 'NT').candidate, isNull);
      expect(read(body, sender: '14155').candidate!.clear, isFalse);
      expect(read(body, sender: 'SBL_Alert').candidate!.clear, isTrue);
    });

    test('an account mention with no known verb is kept unclear', () {
      for (final body in [
        'NPR 750 posted against your A/C ##1234.',
        'Your card ##99 transaction: NPR 40 at KFC.',
      ]) {
        expect(money(body).clear, isFalse, reason: body);
      }
      expect(read('Pay Rs 2,300 on delivery of your order').candidate, isNull);
    });

    test('a personal number as sender is never clear', () {
      const body = 'NPR 500 debited from your A/C';
      expect(money(body, sender: '+977 9812345678').clear, isFalse);
      expect(
          parseSms(
                  id: '1',
                  sender: '9812345678',
                  body: body,
                  dateMs: 0,
                  allowedSenders: const ['9812345678'])!
              .clear,
          isTrue);
    });
  });

  group('more bank shapes', () {
    test('Dr. and Cr.', () {
      final out = money('A/C No. 012***456 Dr. by NPR 640.00 on 25/12/2026. '
          'Rmks: NQR,HIMALAYAN JAVA,998877. Bal NPR 3,000');
      expect(out.isIncome, isFalse);
      expect(out.clear, isTrue);
      expect(out.merchant, 'Himalayan Java');
      final into = money('A/C No. 012***456 Cr. by NPR 5,500.00. Bal NPR 8,500');
      expect(into.isIncome, isTrue);
      expect(money('NPR 90 paid to Dr. Sharma Clinic').isIncome, isFalse);
    });

    test('a name inside connectIPS remarks', () {
      final c = money('Your A/C ***7788 is credited with NPR 12,000.00. '
          'Remarks: CIPS/SHYAM THAPA/House rent. Balance: NPR 40,000.00');
      expect(c.merchant, 'Shyam Thapa');
      expect(c.kind, MoneyKind.transfer);
    });

    test('transferred from your account is money out', () {
      final c = money('Fund of NPR 2,000.00 has been transferred from your A/C '
          '**123 to A/C **987 of HARI PRASAD.');
      expect(c.isIncome, isFalse);
      expect(c.other, '**987');
    });

    test('a bank named ATM is still cash', () {
      expect(
          money('NPR 3,000.00 withdrawn from A/C ...5566 at NMB ATM PULCHOWK.')
              .kind,
          MoneyKind.cash);
    });

    test('a charge named in remarks stays in the note', () {
      expect(
          money('###1234 is debited by NPR 8.00. Remarks: SMS CHARGE. '
                  'Av Bal: 40,000')
              .note,
          'SMS CHARGE');
    });

    test('a loaded wallet', () {
      expect(
          money('Your IME Pay wallet has been loaded with NPR 2,000.',
                  sender: 'IMEPAY')
              .kind,
          MoneyKind.load);
    });

    test('a card bill receipt is not clear income', () {
      final c = money('Your Nabil Credit Card XX9012 payment of NPR 12,000 has '
          'been received. Thank you.');
      expect(c.isIncome, isFalse);
      expect(c.clear, isFalse);
    });

    test('deposit adverts', () {
      leftOut(
          'Get 8% interest on fixed deposit of Rs 1,00,000 and above. Open '
          'your account today!',
          LeftOut.offer);
    });
  });

  test('3000 readings are quick', () {
    void readAll(int n) {
      for (var i = 0; i < n; i++) {
        final x = _probe[i % _probe.length];
        readSms(id: '1', sender: x.$1, body: x.$2, dateMs: 0);
      }
    }

    readAll(_probe.length);
    final watch = Stopwatch()..start();
    readAll(3000);
    // ignore: avoid_print
    print('3000 readings: ${watch.elapsedMilliseconds} ms');
    // A guard only: the time varies a lot when other tests share the machine.
    expect(watch.elapsedMilliseconds, lessThan(10000));
  });

  test('words inside long remarks at the end never break the reader', () {
    for (final sender in ['LBBL_ALERT', 'eSewa', 'com.example.bank']) {
      final r = readSms(
        id: 'x',
        sender: sender,
        body:
            'Dear Customer, NPR 740.00 has been withdrawn from your A/C 021##77 '
            'on 2/05/2026. Remarks: 98XXXXXXXX wallet topup Load eSewa transfer '
            'sent paid;5521',
        dateMs: 1700000000000,
      );
      expect(r.candidate?.amount, 740);
      expect(r.candidate?.isIncome, isFalse, reason: sender);
    }
  });

  test('a verb after the remarks is still found', () {
    final r = readSms(
      id: 'x',
      sender: 'MY_BANK',
      body: 'NPR 640.00 Remarks: order of books, please note it was debited.',
      dateMs: 1700000000000,
    );
    expect(r.candidate?.isIncome, isFalse);
    expect(r.candidate?.askWay, isFalse);
  });

  test('categories match whole words', () {
    final cats = defaultCategories();
    String cat(String body) =>
        categorizeSms(merchant: '', body: body, candidates: cats);
    expect(cat('business smart small current'), 'other');
    expect(cat('bus fare'), 'travel');
    expect(cat('house rent'), 'rent');
  });

  test('income only gets income categories', () {
    final cats = defaultCategories();
    String cat(String body) => categorizeSms(
        merchant: '', body: body, candidates: cats, income: true);
    expect(cat('Salary credited'), 'income_salary');
    expect(cat('interest credited'), 'income_interest');
    expect(cat('reversal of payment'), 'income_refund');
    expect(cat('received from Bhatbhateni'), 'income_other');
    expect(
        categorizeSms(
            merchant: '',
            body: '',
            candidates: defaultCategories()
                .where((c) => c.type == 'income' && c.id != 'income_other')
                .toList(),
            income: true),
        'income_salary');
  });
}