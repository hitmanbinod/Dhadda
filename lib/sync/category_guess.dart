import '../category_rules.dart';
import '../models.dart';

/// Picks a category for an entry read from a message, on the phone only.
/// First answer wins: the owner's rules, what the owner did before, a
/// category's own name, then the word lists. It never adds a category.
class CategoryGuesser {
  CategoryGuesser({
    required this.categories,
    required this.rules,
    required Iterable<Txn> entries,
  }) {
    _learn(entries);
  }

  final List<Category> categories;
  final List<CategoryRule> rules;

  late final _ids = {for (final c in categories) c.id};

  /// Keyed by 'expense|word' and 'income|word'.
  final _byMerchant = <String, Map<String, _Uses>>{};
  final _byWord = <String, Map<String, _Uses>>{};

  void _learn(Iterable<Txn> entries) {
    final typeOf = {for (final c in categories) c.id: c.type};
    final useful = [
      for (final e in entries)
        // An earlier miss teaches nothing.
        if (e.categoryId != 'other' &&
            e.categoryId != 'income_other' &&
            typeOf[e.categoryId] == e.type)
          e,
    ]..sort((a, b) => a.date.compareTo(b.date));
    for (var i = 0; i < useful.length; i++) {
      final e = useful[i];
      // The newest counts a little more.
      final weight = 1 + 0.25 * (i + 1) / useful.length;
      var merchant = e.merchant ?? '';
      var note = e.note;
      // Money received keeps who sent it at the start of the note.
      if (merchant.isEmpty && note.startsWith('From ')) {
        final cut = note.indexOf(' · ');
        merchant = note.substring(5, cut < 0 ? note.length : cut);
        note = cut < 0 ? '' : note.substring(cut + 3);
      }
      void count(Map<String, Map<String, _Uses>> index, String key) {
        final uses = (index['${e.type}|$key'] ??= {})[e.categoryId] ??= _Uses();
        uses.count++;
        uses.weight += weight;
      }

      final name = _words(merchant).join(' ');
      if (name.isNotEmpty && !_goBetweens.contains(name)) {
        count(_byMerchant, name);
      }
      for (final word in {..._telling(note), ..._telling(merchant)}) {
        count(_byWord, word);
      }
    }
  }

  /// What payments like this one got before, most first. [guess] picks one
  /// only with a clear lead; these are for offering.
  List<String> ranked({
    required String merchant,
    required String note,
    required bool income,
  }) {
    final type = income ? 'income' : 'expense';
    final total = <String, double>{};
    void add(Map<String, _Uses>? uses) => uses?.forEach(
      (id, u) => total[id] = (total[id] ?? 0) + u.weight,
    );
    add(_byMerchant['$type|${_words(merchant).join(' ')}']);
    for (final word in {..._telling(note), ..._telling(merchant)}) {
      add(_byWord['$type|$word']);
    }
    return total.keys.toList()..sort((a, b) => total[b]!.compareTo(total[a]!));
  }

  /// The category with a clear lead, else null.
  static String? _leader(Map<String, _Uses>? uses, {required int least}) {
    if (uses == null) return null;
    String? best;
    var top = 0.0, second = 0.0, count = 0;
    for (final e in uses.entries) {
      if (e.value.weight > top) {
        second = top;
        top = e.value.weight;
        best = e.key;
        count = e.value.count;
      } else if (e.value.weight > second) {
        second = e.value.weight;
      }
    }
    // Two uses against one is clear; one against one never is.
    return count >= least && top >= 1.6 * second ? best : null;
  }

  /// The id to use; empty when there is no category of this direction.
  /// [body] is the whole message, looked at only when it says more than the
  /// merchant and note do.
  String guess({
    required String merchant,
    required String note,
    required bool income,
    String body = '',
  }) {
    final type = income ? 'income' : 'expense';
    final usable = [
      for (final c in categories)
        if ((c.type == 'income') == income) c,
    ];
    if (usable.isEmpty) return '';
    final bare = merchant.isEmpty && note.isEmpty;

    for (final text in [merchant, note, if (bare) body]) {
      if (text.isEmpty) continue;
      final rule = matchCategoryRule(
        rules,
        note: text,
        type: type,
        validCategoryIds: _ids,
      );
      if (rule != null) return rule.categoryId;
    }

    final name = _words(merchant).join(' ');
    var learned = _leader(_byMerchant['$type|$name'], least: 1);
    for (final word in [..._telling(note), ..._telling(merchant)]) {
      learned ??= _leader(_byWord['$type|$word'], least: 2);
    }
    if (learned != null) return learned;

    // The note says what was bought; the merchant only who was paid.
    final texts = [
      _padded(note),
      _padded(merchant),
      if (bare) _padded(body),
    ];
    for (final text in texts) {
      for (final c in usable) {
        final own = _words(c.name).join(' ');
        if (own.length > 2 && own != 'other' && text.contains(' $own ')) {
          return c.id;
        }
      }
    }

    // A bank often says "salary" or "interest" outside the remarks.
    if (income && !bare) texts.add(_padded(body));
    for (final text in texts) {
      final idea = _idea(text, income);
      if (idea == null) continue;
      final id = _categoryFor(idea, usable);
      if (id != null) return id;
    }

    final other = income ? 'income_other' : 'other';
    return usable.any((c) => c.id == other) ? other : usable.first.id;
  }

  static String? _idea(String padded, bool income) {
    if (padded.length < 3) return null;
    final lists = income ? _incomeIdeas : _expenseIdeas;
    // Phrases first: "pani puri" is not a water bill.
    for (final phrases in const [true, false]) {
      for (final list in lists) {
        for (final word in list.words) {
          if (word.contains(' ') != phrases) continue;
          if (padded.contains(' $word ')) return list.idea;
        }
      }
    }
    return null;
  }

  static String? _categoryFor(String idea, List<Category> usable) {
    String? next = idea;
    while (next != null) {
      final known = _ideas[next]!;
      String? named() {
        for (final name in known.names) {
          for (final c in usable) {
            if (c.id != known.id && c.name.trim().toLowerCase() == name) {
              return c.id;
            }
          }
        }
        return null;
      }

      // These came after the first release: whoever had already made one of
      // their own ("Entertainment") keeps getting theirs.
      if (_later.contains(next)) {
        final own = named();
        if (own != null) return own;
      }
      for (final c in usable) {
        if (c.id == known.id) return c.id;
      }
      final own = named();
      if (own != null) return own;
      next = known.parent;
    }
    return null;
  }
}

const _later = {'education', 'fun', 'groceries'};

class _Uses {
  int count = 0;
  double weight = 0;
}

final _word = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
final _digit = RegExp(r'\p{N}', unicode: true);

Iterable<String> _words(String text) =>
    _word.allMatches(text.toLowerCase()).map((m) => m[0]!);

/// Whole words only: "bus" is not in "business".
String _padded(String text) => ' ${_words(text).join(' ')} ';

/// Words that can say something about a category.
Iterable<String> _telling(String text) => _words(text).where(
  (w) => w.length > 1 && !_stopWords.contains(w) && !_digit.hasMatch(w),
);

/// Whether [name] only says which service carried the money.
bool isGoBetween(String name) => _goBetweens.contains(_words(name).join(' '));

/// Who the money went through, not who was paid: a pharmacy bill paid with
/// eSewa says nothing about the next eSewa payment.
const _goBetweens = {
  'esewa', 'khalti', 'ime khalti', 'ime pay', 'imepay', 'fonepay', //
  'prabhu pay', 'connectips', 'paypal', 'venmo', 'cash app', 'revolut',
  'phonepe', 'paytm', 'google pay', 'gpay', 'easypaisa', 'jazzcash',
};

const _stopWords = {
  'the', 'and', 'for', 'from', 'to', 'of', 'at', 'in', 'on', 'by', 'with', //
  'my', 'ko', 'lai', 'ma', 'ra', 'le', 'payment', 'paid', 'pay', 'qr', 'fund',
  'trf', 'frm', 'transfer', 'bank', 'money', 'amount', 'rs', 'npr', 'ltd',
  'pvt', 'limited',
  // Go-betweens, as above.
  'esewa', 'khalti', 'ime', 'imepay', 'fonepay', 'connectips', 'paypal',
  'venmo', 'revolut', 'phonepe', 'paytm', 'google', 'gpay', 'easypaisa',
  'jazzcash',
  // Dhadda's own wording for a bank's "ESEW-Utility Payme". Entries filed
  // wrongly before must not teach it; the word list says Bills.
  'utility',
};

typedef _Idea = ({String id, List<String> names, String? parent});

const _ideas = <String, _Idea>{
  'food': (
    id: 'food',
    names: ['food', 'food & drinks', 'dining', 'restaurant', 'snacks', 'khaja'],
    parent: null,
  ),
  'groceries': (
    id: 'groceries',
    names: ['groceries', 'grocery', 'kirana'],
    parent: 'food',
  ),
  'travel': (
    id: 'travel',
    names: ['travel', 'transport', 'transportation'],
    parent: null,
  ),
  'fuel': (id: 'fuel', names: ['fuel', 'petrol'], parent: 'travel'),
  'bills': (
    id: 'bills',
    names: ['bills & utilities', 'bills', 'utilities'],
    parent: null,
  ),
  'education': (
    id: 'education',
    names: ['education', 'school', 'study', 'studies', 'fees'],
    parent: 'bills',
  ),
  'health': (
    id: 'health',
    names: ['health', 'medical', 'medicine'],
    parent: null,
  ),
  'shopping': (id: 'shopping', names: ['shopping'], parent: null),
  'rent': (id: 'rent', names: ['rent'], parent: null),
  'fun': (
    id: 'fun',
    names: ['fun', 'entertainment', 'leisure', 'movies'],
    parent: null,
  ),
  'investment': (
    id: '',
    names: ['investment', 'investments', 'shares', 'savings'],
    parent: null,
  ),
  'salary': (id: 'income_salary', names: ['salary'], parent: null),
  'interest': (id: 'income_interest', names: ['interest'], parent: null),
  'bonus': (id: 'income_bonus', names: ['bonus'], parent: null),
  'refund': (id: 'income_refund', names: ['refund', 'refunds'], parent: null),
  'gift': (id: 'income_gift', names: ['gift', 'gifts'], parent: null),
  'business': (id: 'income_business', names: ['business'], parent: null),
};

typedef _List = ({String idea, List<String> words});

/// Earlier lists win: "movie ticket" is fun, not travel.
final _expenseIdeas = <_List>[
  _list(
    'rent',
    'rent,kotha,bhada,ghar bhada,kotha bhada,भाडा,कोठा',
  ),
  _list(
    'fuel',
    'petrol,diesel,fuel,petroleum,oil nigam,पेट्रोल,डिजेल',
  ),
  _list(
    'fun',
    'movie,movies,cinema,cinemas,film,films,game,games,netflix,spotify,'
        'सिनेमा,फिल्म',
  ),
  _list(
    'education',
    'school,college,tuition,campus,fee,fees,स्कुल,कलेज,शुल्क',
  ),
  _list(
    'health',
    'medical,medicine,pharmacy,pharma,aushadhi,ausadhi,clinic,hospital,lab,'
        'dental,doctor,औषधि,अस्पताल,क्लिनिक',
  ),
  _list(
    'food',
    'chiya,chiyaa,tea,coffee,khaja,khana,momo,cafe,bakery,sweets,sweet,'
        'restaurant,resturant,canteen,hotel,popcorn,lunch,dinner,breakfast,'
        'snacks,pizza,burger,food,foodmandu,cake,panipuri,pani puri,'
        'चिया,खाजा,खाना,मम,मःम',
  ),
  _list(
    'groceries',
    'masu,meat,meat shop,chicken,mutton,anda,egg,eggs,dudh,milk,dairy,dahi,'
        'paneer,tarkari,vegetable,vegetables,sabji,fruit,fruits,chamal,rice,'
        'daal,garlic,onion,potato,bread,kirana,grocery,groceries,'
        'मासु,अण्डा,अन्डा,दूध,दुध,दही,पनीर,तरकारी,चामल,दाल',
  ),
  _list(
    'travel',
    'pathao,indrive,taxi,bus,ticket,micro,sajha,yatayat,fare,flight,airlines,'
        'air,travels,gadi bhada,bus bhada,micro bhada,taxi bhada,'
        'बस,ट्याक्सी,टिकट',
  ),
  _list(
    'bills',
    'nea,bijuli,electricity,pani,water,khanepani,worldlink,vianet,internet,'
        'wifi,ncell,ntc,recharge,topup,top up,utility,utilities,bill,bills,insurance,'
        'बिजुली,पानी,रिचार्ज',
  ),
  _list(
    'investment',
    'ipo,fpo,share,shares,asba,sip,mutual fund',
  ),
  _list(
    'shopping',
    'mobile gallery,gallery,fashion,mart,store,stores,traders,daraz,sastodeal,'
        'bhatbhateni,supermarket,mall,shopping,jutta,shoes,luga,kapada,clothes,'
        'thamel,जुत्ता,लुगा,कपडा',
  ),
];

final _incomeIdeas = <_List>[
  _list('salary', 'salary,talab,तलब'),
  _list('interest', 'interest,byaj,byaaj,ब्याज'),
  _list('bonus', 'bonus'),
  _list('refund', 'refund,refunded,reversal,reversed'),
  _list('gift', 'gift,upahar'),
  _list('business', 'business,sales'),
];

_List _list(String idea, String words) =>
    (idea: idea, words: words.split(','));
