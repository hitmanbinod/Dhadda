// Which category an entry read from a message gets. Every name is made up.
import 'package:expense/category_rules.dart';
import 'package:expense/models.dart';
import 'package:expense/sync/category_guess.dart';
import 'package:flutter_test/flutter_test.dart';

/// (merchant, note, category) on the default categories.
const _expenses = [
  ('', 'chiya', 'food'),
  ('', 'khaja', 'food'),
  ('', 'khana', 'food'),
  ('', 'masu anda', 'groceries'),
  ('', 'dudh', 'groceries'),
  ('', 'dahi paneer', 'groceries'),
  ('', 'tarkari', 'groceries'),
  ('', 'chamal daal', 'groceries'),
  ('Sunrise Traders', 'garlic', 'groceries'),
  ('Concession', 'popcorn', 'food'),
  ('Hill Dairy and Bakery', '', 'food'),
  ('Sunrise Meat Shop', '', 'groceries'),
  ('Hill Kirana Store', '', 'groceries'),
  ('Lake Cafe', '', 'food'),
  ('Ram Sweets', '', 'food'),
  ('', 'momo', 'food'),
  ('', 'pani puri', 'food'),
  ('', 'चिया', 'food'),
  ('', 'तरकारी', 'groceries'),
  ('Pathao', '', 'travel'),
  ('inDrive', '', 'travel'),
  ('', 'taxi', 'travel'),
  ('', 'bus ticket', 'travel'),
  ('Sajha Yatayat', '', 'travel'),
  ('', 'micro bhada', 'travel'),
  ('', 'gadi bhada', 'travel'),
  ('Hill Petrol Pump', '', 'fuel'),
  ('', 'diesel', 'fuel'),
  ('', 'पेट्रोल', 'fuel'),
  ('NEA', '', 'bills'),
  ('', 'bijuli', 'bills'),
  ('', 'pani bill', 'bills'),
  ('WorldLink', '', 'bills'),
  ('Vianet', '', 'bills'),
  ('Ncell', '', 'bills'),
  ('NTC', 'recharge', 'bills'),
  ('', 'topup', 'bills'),
  ('eSewa', 'Utility payment', 'bills'),
  ('Hill School', '', 'education'),
  ('', 'college fee', 'education'),
  ('Hill Medical', '', 'health'),
  ('City Pharmacy', '', 'health'),
  ('', 'aushadhi', 'health'),
  ('Lake Clinic', '', 'health'),
  ('Peace Hospital', '', 'health'),
  ('', 'lab test', 'health'),
  ('', 'औषधि', 'health'),
  ('Hill Mobile Gallery', '', 'shopping'),
  ('Sunrise Fashion', '', 'shopping'),
  ('Big Mart', '', 'shopping'),
  ('Sunrise Traders', '', 'shopping'),
  ('Daraz', '', 'shopping'),
  ('Bhatbhateni', '', 'shopping'),
  ('', 'jutta', 'shopping'),
  ('', 'luga', 'shopping'),
  ('Hari Thapa', 'bhada', 'rent'),
  ('', 'kotha rent', 'rent'),
  // Nothing among the defaults fits.
  ('Hari Thapa', 'movie', 'other'),
  ('', 'netflix', 'other'),
  ('', 'ipo', 'other'),
  ('Hari Thapa', '', 'other'),
  ('', 'business smart small current', 'other'),
];

const _incomes = [
  ('', 'salary', 'income_salary'),
  ('', 'तलब', 'income_salary'),
  ('', 'interest', 'income_interest'),
  ('', 'bonus', 'income_bonus'),
  ('', 'refund', 'income_refund'),
  ('', 'gift', 'income_gift'),
  ('', 'business', 'income_business'),
  ('Hari Thapa', 'masu anda chiya', 'income_other'),
];

Category _custom(String id, String name, {String type = 'expense'}) =>
    Category(id: id, name: name, icon: 0, color: 0, type: type);

var _date = 0;
Txn _entry(
  String categoryId, {
  String merchant = '',
  String note = '',
  String type = 'expense',
}) => Txn(
  id: '${_date++}',
  type: type,
  amount: 1,
  categoryId: categoryId,
  date: _date,
  note: note,
  merchant: merchant.isEmpty ? null : merchant,
);

CategoryGuesser _guesser({
  List<Category>? categories,
  List<CategoryRule> rules = const [],
  List<Txn> entries = const [],
}) => CategoryGuesser(
  categories: categories ?? defaultCategories(),
  rules: rules,
  entries: entries,
);

String _guess(
  CategoryGuesser g, {
  String merchant = '',
  String note = '',
  bool income = false,
}) => g.guess(merchant: merchant, note: note, income: income);

void main() {
  test('the default categories', () {
    final g = _guesser();
    expect(_expenses.length + _incomes.length, greaterThanOrEqualTo(60));
    for (final (merchant, note, category) in _expenses) {
      expect(
        _guess(g, merchant: merchant, note: note),
        category,
        reason: '$merchant / $note',
      );
    }
    for (final (merchant, note, category) in _incomes) {
      expect(
        _guess(g, merchant: merchant, note: note, income: true),
        category,
        reason: '$merchant / $note',
      );
    }
  });

  test('learns from the same merchant, one use being enough', () {
    final g = _guesser(entries: [_entry('health', merchant: 'Lake Cafe')]);
    expect(_guess(g, merchant: 'LAKE CAFE', note: 'chiya'), 'health');
  });

  test('a word needs two uses and a clear lead', () {
    final once = _guesser(entries: [_entry('travel', note: 'office')]);
    expect(_guess(once, note: 'office'), 'other');
    final twice = _guesser(
      entries: [
        _entry('travel', note: 'office'),
        _entry('travel', note: 'to office'),
      ],
    );
    expect(_guess(twice, note: 'office'), 'travel');
    final split = _guesser(
      entries: [
        _entry('travel', note: 'office'),
        _entry('travel', note: 'office'),
        _entry('bills', note: 'office'),
        _entry('bills', note: 'office'),
      ],
    );
    expect(_guess(split, note: 'office'), 'other');
  });

  test('a split merchant falls back to the words', () {
    final g = _guesser(
      entries: [
        _entry('travel', merchant: 'Hari Thapa'),
        _entry('bills', merchant: 'Hari Thapa'),
      ],
    );
    expect(_guess(g, merchant: 'Hari Thapa', note: 'chiya'), 'food');
  });

  test('money received learns from who sent it', () {
    final g = _guesser(
      entries: [
        _entry('income_business', note: 'From Sita Rai · dal', type: 'income'),
      ],
    );
    expect(_guess(g, merchant: 'Sita Rai', income: true), 'income_business');
    expect(_guess(g, merchant: 'Sita Rai'), 'other');
  });

  test('a payment app is not a merchant', () {
    final g = _guesser(
      entries: [
        _entry('health', merchant: 'eSewa', note: 'aushadhi'),
        _entry('health', merchant: 'eSewa', note: 'Utility payment'),
        _entry('health', merchant: 'eSewa', note: 'Utility payment'),
        _entry('health', merchant: 'Google Pay'),
      ],
    );
    expect(_guess(g, merchant: 'eSewa', note: 'Utility payment'), 'bills');
    expect(_guess(g, merchant: 'eSewa', note: 'chiya'), 'food');
    expect(_guess(g, merchant: 'eSewa'), 'other');
    expect(_guess(g, merchant: 'Google Pay'), 'other');
  });

  test('a rule still decides for a payment app', () {
    final g = _guesser(
      rules: const [CategoryRule(id: '1', text: 'esewa', categoryId: 'rent')],
    );
    expect(_guess(g, merchant: 'eSewa', note: 'Utility payment'), 'rent');
  });

  test('Other teaches nothing', () {
    final g = _guesser(
      entries: [
        for (var i = 0; i < 5; i++)
          _entry('other', merchant: 'Lake Cafe', note: 'chiya'),
        _entry('health', merchant: 'Lake Cafe'),
      ],
    );
    expect(_guess(g, merchant: 'Lake Cafe', note: 'chiya'), 'health');
  });

  test('rules come first, merchant before note', () {
    final g = _guesser(
      rules: const [
        CategoryRule(id: '1', text: 'garlic', categoryId: 'rent'),
        CategoryRule(id: '2', text: 'sunrise', categoryId: 'health'),
      ],
      entries: [_entry('travel', merchant: 'Sunrise Traders')],
    );
    expect(_guess(g, merchant: 'Sunrise Traders', note: 'garlic'), 'health');
    expect(_guess(g, note: 'garlic'), 'rent');
  });

  test('custom categories by their own name and by what people call them', () {
    final g = _guesser(
      categories: [
        ...defaultCategories(),
        _custom('c1', 'Groceries'),
        _custom('c2', 'Entertainment'),
        _custom('c3', 'Education'),
        _custom('c4', 'Futsal'),
        _custom('c5', 'Investments'),
      ],
    );
    expect(_guess(g, note: 'garlic'), 'c1');
    expect(_guess(g, note: 'chiya'), 'food');
    expect(_guess(g, note: 'movie ticket'), 'c2');
    expect(_guess(g, note: 'college fee'), 'c3');
    expect(_guess(g, merchant: 'Hill Futsal'), 'c4');
    expect(_guess(g, note: 'ipo'), 'c5');
  });

  test('a deleted category is never guessed', () {
    final g = _guesser(
      categories: [
        for (final c in defaultCategories())
          if (c.id != 'fuel' && c.id != 'food') c,
      ],
      rules: const [CategoryRule(id: '1', text: 'petrol', categoryId: 'fuel')],
      entries: [_entry('food', merchant: 'Lake Cafe')],
    );
    expect(_guess(g, note: 'petrol'), 'travel');
    expect(_guess(g, merchant: 'Lake Cafe'), 'other');
  });

  test('5,000 entries: indexed once, then quick', () {
    final watch = Stopwatch()..start();
    final g = _guesser(
      entries: [
        for (var i = 0; i < 5000; i++)
          _entry('food', merchant: 'Shop ${i % 300}', note: 'weekly things'),
      ],
    );
    for (var i = 0; i < 100; i++) {
      expect(_guess(g, merchant: 'Shop $i'), 'food');
    }
    // A guard only.
    expect(watch.elapsedMilliseconds, lessThan(2000));
  });
}
