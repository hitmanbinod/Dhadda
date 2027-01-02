// Siddhartha Bank wording, end to end: message -> reading -> sorting -> title,
// note, category and section. Every name and number is made up.
import 'package:expense/store.dart';
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/sms_parse.dart';
import 'package:expense/sync/sms_scan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _sms(String narration, {bool into = false, String at = '11:21:02'}) =>
    'Dear RITA, AC 0###12345678, NPR 150.00 '
    '${into ? 'deposited' : 'withdrawn'} on 25/12/2026 $at for $narration\n'
    'Siddhartha Bank';

typedef _Want = ({String section, String title, String note, String category});

_Want _ready(String title, String note, String category) =>
    (section: 'ready', title: title, note: note, category: category);
_Want _ask(String title, [String note = '']) =>
    (section: 'ask', title: title, note: note, category: '');
_Want _moved(String title) =>
    (section: 'moved', title: title, note: '', category: '');
_Want _charge() => _ready(kBankCharge, kBankCharge, 'other');

const _in = true;
const _out = false;

/// The wording the release was asked for.
final _given = <(String, bool, _Want)>[
  (
    'QR Payment to SUNRISE TRADERS - garlic',
    _out,
    _ready('Sunrise Traders', 'garlic', 'groceries'),
  ),
  (
    'QR Payment to Sunrise Meat Shop - chicken',
    _out,
    _ready('Sunrise Meat Shop', 'chicken', 'groceries'),
  ),
  (
    'QR Payment to HILL DAIRY AND BAKERY - milk',
    _out,
    _ready('Hill Dairy and Bakery', 'milk', 'groceries'),
  ),
  (
    'QR Payment to Concession - popcorn',
    _out,
    _ready('Concession', 'popcorn', 'food'),
  ),
  ('Fund Trf to HARI THAPA-movie', _out, _ready('Hari Thapa', 'movie', 'other')),
  (
    'Fund Trf frm HARI THAPA-masu anda chiya',
    _in,
    _ready('Hari Thapa', 'masu anda chiya', 'income_other'),
  ),
  (
    'Fund Trf frm NABIL BANK LTD -LAW:123456789012',
    _in,
    _moved('eSewa to Bank'),
  ),
  (
    'Fund Trf to NABIL BANK LTD (ESEW-9800000001,24',
    _out,
    _ask('To 9800000001'),
  ),
  (
    'Fund Trf to NABIL BANK LTD (ESEW-Utility Payme',
    _out,
    _ready('eSewa', 'Utility payment', 'bills'),
  ),
  ('Fund Trf to IME KHALTI LIMITED-980000001', _out, _ask('To Khalti')),
  ('Fund Trf frm IME KHALTI LIMI-deposit', _in, _moved('Khalti to Bank')),
  (
    'Fund Trf to A/C PAYABLE KHALTI-LP-KHALTI@12345',
    _out,
    _ready('Khalti', '', 'other'),
  ),
  (
    'Fund Trf to A/C PAYABLE IBFT (IN-deposit,RBBAN',
    _out,
    _ask('Bank transfer', 'deposit'),
  ),
  (
    'Fund Trf frm A/C PAYABLE IBF-FON:IBFT:1234567',
    _in,
    _ask('Bank transfer'),
  ),
  ('Fund Trf to A/C PAYABLE NPS (NEP-ipo', _out, _ask('Bank transfer', 'ipo')),
  (
    'KAMANA /Sita Rai/MOB_SIDBL_XP-1234567/SIDB',
    _out,
    _ready('Sita Rai', '', 'other'),
  ),
  (
    'cIPS/RITA SHARMA/1234/Nilam Sharma',
    _out,
    _ready('Nilam Sharma', '', 'other'),
  ),
  ('cIPS/RITA SHARMA/1234', _out, _ask('Bank transfer')),
  ('Fund Transfer @', _out, _charge()),
  ('Asba Charge Collec Dr for: ABCD : 12345678901', _out, _charge()),
];

/// Further wording in the same style: cut off, initials, dashes, slashes,
/// digits, Devanagari, nothing typed.
final _further = <(String, bool, _Want)>[
  (
    'QR Payment to SUNRISE TRADERS - gar',
    _out,
    _ready('Sunrise Traders', 'gar', 'shopping'),
  ),
  (
    'QR Payment to BIG MART - BANESHWOR - milk bread',
    _out,
    _ready('Big Mart - Baneshwor', 'milk bread', 'groceries'),
  ),
  (
    'QR Payment to SAI-KRIPA KIRANA - chamal',
    _out,
    _ready('Sai-Kripa Kirana', 'chamal', 'groceries'),
  ),
  (
    'QR Payment to EVEREST PHARMACY - ',
    _out,
    _ready('Everest Pharmacy', '', 'health'),
  ),
  (
    'QR Payment to R.K. SUPPLIERS PVT LTD',
    _out,
    _ready('R.K. Suppliers', '', 'other'),
  ),
  ('Fund Trf to R K SHARMA-bhada', _out, _ready('R K Sharma', 'bhada', 'rent')),
  (
    'Fund Trf to HARI THAPA-tea-khaja',
    _out,
    _ready('Hari Thapa', 'tea-khaja', 'food'),
  ),
  (
    'Fund Trf to HARI THAPA-2/3 share of dinner',
    _out,
    _ready('Hari Thapa', '2/3 share of dinner', 'food'),
  ),
  ('Fund Trf to HARI THAPA-दूध', _out, _ready('Hari Thapa', 'दूध', 'groceries')),
  ('Fund Trf to HARI THAPA-', _out, _ready('Hari Thapa', '', 'other')),
  ('Fund Trf to HARI THAPA', _out, _ready('Hari Thapa', '', 'other')),
  (
    'Fund Trf to SAI-KRIPA SUPPLIERS-rice',
    _out,
    _ready('Sai-Kripa Suppliers', 'rice', 'groceries'),
  ),
  (
    'Fund Trf frm SITA K. RAI - rent',
    _in,
    _ready('Sita K. Rai', 'rent', 'income_other'),
  ),
  (
    'Fund Trf to HARI THAPA-Pathao fare 120',
    _out,
    _ready('Hari Thapa', 'Pathao fare 120', 'travel'),
  ),
  ('Fund Trf to NABIL BANK LTD (ESEW-98000', _out, _ask('To eSewa')),
  (
    'Fund Trf to NABIL BANK LTD (ESEW-Util',
    _out,
    _ready('eSewa', 'Utility payment', 'bills'),
  ),
  (
    'QR Payment to KATHMANDU PETROL PUMP - petrol',
    _out,
    _ready('Kathmandu Petrol Pump', 'petrol', 'fuel'),
  ),
  ('QR Payment to NEA - bijuli bill', _out, _ready('NEA', 'bijuli bill', 'bills')),
  (
    'QR Payment to Cafe 7-Eleven - momo',
    _out,
    _ready('Cafe 7-Eleven', 'momo', 'food'),
  ),
  ('KAMANA /Sita Ra', _out, _ready('Sita Ra', '', 'other')),
  (
    'Fund Trf to ABC BIKAS BANK LTD-loan',
    _out,
    _ask('Bank transfer', 'loan'),
  ),
  (
    'Fund Trf frm HARI THAPA-salary',
    _in,
    _ready('Hari Thapa', 'salary', 'income_salary'),
  ),
  ('ATM WDL KALANKI', _out, _moved('Cash from ATM')),
  (
    'POS PURCHASE SUNRISE MART',
    _out,
    _ready('POS PURCHASE SUNRISE MART', 'POS PURCHASE SUNRISE MART', 'shopping'),
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ExpenseStore store;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
  });

  var time = 0;
  ({SmsReading reading, String sender, String body, int dateMs}) message(
    String body, {
    String sender = 'SBL_Alert',
    int? dateMs,
  }) {
    final date = dateMs ?? 1798000000000 + 3600000 * 3 * time++;
    return (
      reading: readSms(id: '$date', sender: sender, body: body, dateMs: date),
      sender: sender,
      body: body,
      dateMs: date,
    );
  }

  CaptureSorted sort(
    List<({SmsReading reading, String sender, String body, int dateMs})> all, {
    List<String> mine = const [],
  }) => sortCaptures(
    messages: all,
    known: const [],
    entries: const [],
    mine: mine,
    notMine: const [],
  );

  _Want got(CaptureSorted sorted) {
    if (sorted.moved.isNotEmpty) return _moved(moveTitle(sorted.moved.single));
    final row = [...sorted.ready, ...sorted.check].single;
    final c = row.candidate;
    if (row.askOwner) return _ask(askTitle(c), c.note);
    return (
      section: sorted.ready.isEmpty ? 'check' : 'ready',
      title: captureTitle(row),
      note: c.note,
      category: captureCategory(store, row),
    );
  }

  for (final (name, table) in [('given', _given), ('further', _further)]) {
    group(name, () {
      for (final (narration, into, want) in table) {
        test(narration, () {
          final m = message(_sms(narration, into: into));
          expect(m.reading.candidate?.amount, 150);
          expect(m.reading.candidate?.isIncome, into);
          expect(got(sort([m])), want);
        });
      }
    });
  }

  test('the signature is never part of anything', () {
    for (final (narration, into, _) in [..._given, ..._further]) {
      final c = message(_sms(narration, into: into)).reading.candidate!;
      expect('${c.merchant} ${c.note}', isNot(contains('Siddhartha')));
    }
  });

  test('a load to the owner\'s own number is moved', () {
    final m = message(_sms('Fund Trf to NABIL BANK LTD (ESEW-9800000001,24'));
    final c = m.reading.candidate!;
    expect((c.other, c.otherName, c.kind), (
      '9800000001',
      'eSewa',
      MoneyKind.load,
    ));
    expect(got(sort([m], mine: ['9800000001'])), _moved('Bank to eSewa'));
  });

  test('a number only when all ten digits are there', () {
    final c = message(
      _sms('Fund Trf to IME KHALTI LIMITED-9800000001'),
    ).reading.candidate!;
    expect(c.other, '9800000001');
    expect(
      message(
        _sms('Fund Trf to IME KHALTI LIMITED-980000001'),
      ).reading.candidate!.other,
      '',
    );
  });

  test('references, and two equal payments a minute apart', () {
    final a = message(
      _sms('KAMANA /Sita Rai/MOB_SIDBL_XP-1234567/SIDB'),
      dateMs: 1798000000000,
    );
    final b = message(
      _sms('KAMANA /Sita Rai/MOB_SIDBL_XP-7654321/SIDB', at: '11:22:02'),
      dateMs: 1798000060000,
    );
    expect(a.reading.candidate!.reference, '1234567');
    expect(sort([a, b]).ready, hasLength(2));
  });

  test('own money still pairs with the other side', () {
    final bank = message(
      _sms('Fund Trf frm IME KHALTI LIMI-deposit', into: true),
      dateMs: 1798000000000,
    );
    final wallet = message(
      'NPR 150.00 has been debited for bank transfer.',
      sender: 'Khalti',
      dateMs: 1798000030000,
    );
    final sorted = sort([bank, wallet]);
    expect(sorted.moved.single.records, hasLength(2));
    expect(moveTitle(sorted.moved.single), 'Khalti to Bank');
  });

  test('the signature alone says which bank', () {
    final m = message(
      _sms('QR Payment to SUNRISE TRADERS - garlic'),
      sender: '9999',
    );
    expect(m.reading.candidate!.merchant, 'Sunrise Traders');
  });

  test('promos are offers, never entries', () {
    for (final body in [
      'Tihar Special Offer! Activate your Virtual Credit Card via Fonepay '
          'Banner in BankSmartXP to get 50% cashback(up to Rs.500) on QR '
          'payments!',
      'Get 50% cashback up to Rs. 200! Promocode: X',
      'Matra 11Pts + Rs.11 ma data pack, redeem now',
    ]) {
      final r = message(body).reading;
      expect(r.candidate, isNull, reason: body);
      expect(r.leftOut, LeftOut.offer, reason: body);
      // From a shop or a show it is nothing at all.
      final other = message(body, sender: 'MOTOSHOW').reading;
      expect(other.leftOut, isNull, reason: body);
      expect(other.candidate, isNull, reason: body);
    }
    final r = message(
      'Still not activated Virtual Credit Card? Enjoy interest-free QR '
      'payments.',
    ).reading;
    expect(r.candidate, isNull);
  });

  test('the general reader: frm, a trailing remark, signature, ESEW', () {
    final c = message(
      'NPR 90.00 debited from A/C ending 1234. Fund Trf to HARI THAPA-movie\n'
      'Example Bank Ltd',
      sender: 'TestBank',
    ).reading.candidate!;
    expect((c.merchant, c.note), ('Hari Thapa', 'movie'));
    final d = message(
      'NPR 90.00 deposited in A/C ending 1234 frm SITA RAI - khaja',
      sender: 'TestBank',
    ).reading.candidate!;
    expect((d.merchant, d.note, d.isIncome), ('Sita Rai', 'khaja', true));
    final e = message(
      'NPR 90.00 debited from A/C ending 1234. ESEW LOAD',
      sender: 'TestBank',
    ).reading.candidate!;
    expect((e.otherName, e.kind), ('eSewa', MoneyKind.load));
  });

  test('Auto trusts this sender', () {
    final m = message(_sms('QR Payment to SUNRISE TRADERS - garlic'));
    expect(isTrustedSms(m.reading.candidate!), isTrue);
  });
}
