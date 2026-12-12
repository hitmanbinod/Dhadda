import 'package:expense/format.dart';
import 'package:expense/widgets/form/amount_field.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Types [keys] one character at a time through the shared formatter, the way
/// a keyboard feeds it. '<' is a backspace.
String type(String keys, {String start = ''}) {
  const formatter = AmountInputFormatter();
  var value = TextEditingValue(
    text: start,
    selection: TextSelection.collapsed(offset: start.length),
  );
  for (final ch in keys.split('')) {
    final text = ch == '<'
        ? (value.text.isEmpty
              ? ''
              : value.text.substring(0, value.text.length - 1))
        : value.text + ch;
    final next = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    value = formatter.formatEditUpdate(value, next);
  }
  return value.text;
}

void main() {
  tearDown(() => setDisplaySymbol('रू'));

  group('typing', () {
    test('99.50 keeps the dot and the decimals', () {
      expect(type('99'), '99');
      expect(type('99.'), '99.');
      expect(type('99.5'), '99.5');
      expect(type('99.50'), '99.50');
      expect(parseAmount(type('99.50')), 99.5);
    });

    test('at most two decimals, a second dot is ignored', () {
      expect(type('12.345'), '12.34');
      expect(type('12.5.'), '12.5');
      expect(type('12..'), '12.');
      expect(type('1.2.3'), '1.23');
    });

    test('leading dot becomes 0. and leading zeros collapse', () {
      expect(type('.'), '0.');
      expect(type('.5'), '0.5');
      expect(type('007'), '7');
      expect(type('0'), '0');
      expect(type('00'), '0');
      expect(type('0.5'), '0.5');
      expect(type('00.5'), '0.5');
      expect(type('0.05'), '0.05');
    });

    test('groups the integer part', () {
      expect(type('1234567.89'), '1,234,567.89');
      expect(type('1234'), '1,234');
      expect(type('1234567890123'), '123,456,789,012');
      expect(type('123456789012.5'), '123,456,789,012.5');
    });

    test('backspace over the dot and digits', () {
      expect(type('99.5<'), '99.');
      expect(type('99.5<<'), '99');
      expect(type('99.5<<<'), '9');
      expect(type('1,234<'), '123');
      expect(type('0.<'), '0');
      expect(type('.<'), '0');
      expect(type('1.05<<'), '1.');
    });

    test('commas are grouping marks, never a decimal mark', () {
      expect(type('12,5'), '125');
      expect(type('1,250'), '1,250');
    });

    test('paste', () {
      expect(formatAmountInput('1,250.75'), '1,250.75');
      expect(formatAmountInput('रू 99.5'), '99.5');
      expect(formatAmountInput('Rs. 1,000'), '1,000');
      expect(formatAmountInput('-12.5'), '12.5');
      expect(formatAmountInput('NPR 12.'), '12.');
      expect(formatAmountInput(''), '');
      expect(formatAmountInput('abc'), '');
    });

    test('the caret stays at the end', () {
      const f = AmountInputFormatter();
      final v = f.formatEditUpdate(
        const TextEditingValue(text: '1'),
        const TextEditingValue(
          text: '1234.5',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      expect(v.text, '1,234.5');
      expect(v.selection.baseOffset, v.text.length);
    });
  });

  group('parseAmount', () {
    test('a trailing dot saves as the whole amount', () {
      expect(parseAmount('12.'), 12);
      expect(parseAmount('1,250.'), 1250);
      expect(parseAmount('0.5'), 0.5);
      expect(parseAmount('99.50'), 99.5);
    });
    test('still strict', () {
      expect(parseAmount('.'), isNull);
      expect(parseAmount('0.'), isNull);
      expect(parseAmount('10.999'), isNull);
      expect(parseAmount('1.2.3'), isNull);
      expect(parseAmount('-5'), isNull);
    });
    test('everything the formatter produces parses', () {
      for (final keys in ['5', '5.', '5.5', '5.55', '1234.5', '0.05']) {
        expect(parseAmount(type(keys)), isNotNull, reason: keys);
      }
    });
  });

  group('rounding to the paisa', () {
    test('roundMoney snaps binary noise', () {
      expect(roundMoney(0.1 + 0.2), 0.3);
      expect(roundMoney(899.999999), 900);
      expect(roundMoney(1.005), 1.01);
      expect(roundMoney(-1.005), -1.01);
      expect(roundMoney(33.33 + 33.33 + 33.34), 100);
    });
    test('never negative zero', () {
      expect(roundMoney(-0.0000001).isNegative, isFalse);
      expect(roundMoney(-0.004), 0);
      expect(moneyNumber(-0.004), '0');
      expect(money(-0.004), 'रू 0');
      expect(money(-0.0), 'रू 0');
    });
    test('sameMoney / isWholeMoney decide at paisa precision', () {
      expect(sameMoney(0.1 + 0.2, 0.3), isTrue);
      expect(sameMoney(100, 33.33 + 33.33 + 33.34), isTrue);
      expect(sameMoney(100, 99.99), isFalse);
      expect(isWholeMoney(899.999999), isTrue);
      expect(isWholeMoney(99.5), isFalse);
    });
  });

  group('display', () {
    test('whole amounts have no decimals, others exactly two', () {
      expect(money(900), 'रू 900');
      expect(money(99.5), 'रू 99.50');
      expect(money(1234567), 'रू 1,234,567');
      expect(money(1234567.5), 'रू 1,234,567.50');
      expect(money(0.05), 'रू 0.05');
      expect(money(899.999999), 'रू 900');
      expect(money(0.1 + 0.2), 'रू 0.30');
      expect(money(-13416968.5), '-रू 13,416,968.50');
      expect(moneyNumber(900), '900');
      expect(moneyNumber(99.5), '99.50');
      expect(moneyNumber(13416968.5), '13,416,968.50');
      expect(money(12, 'A\$'), 'A\$ 12');
      expect(money(12.1, 'A\$'), 'A\$ 12.10');
    });
    test('amountInputText round-trips through the formatter', () {
      for (final v in [900.0, 99.5, 1234567.5, 0.05, 12.34]) {
        final t = amountInputText(v);
        expect(formatAmountInput(t), t);
        expect(parseAmount(t), v);
      }
      expect(amountInputText(1250), '1,250');
    });
  });
}
