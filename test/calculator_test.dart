import 'package:expense/calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int? cents(String text) => evaluateAmount(text).cents;
  CalcIssue? issue(String text) => evaluateAmount(text).issue;

  group('evaluate', () {
    test('a chain of sums', () {
      expect(cents('250 + 120 + 85'), 45500);
      expect(cents('1,000 − 250 − 50'), 70000);
      expect(cents('2 × 3 × 4'), 2400);
      expect(cents('100 ÷ 4 ÷ 5'), 500);
    });
    test('× and ÷ bind tighter than + and −', () {
      expect(cents('2 + 3 × 4'), 1400);
      expect(cents('10 − 6 ÷ 3'), 800);
      expect(cents('2 × 3 + 4 × 5'), 2600);
      expect(cents('100 − 10 × 2 + 5'), 8500);
    });
    test('exact decimals', () {
      expect(cents('0.1 + 0.2'), 30);
      expect(cents('0.1 × 3'), 30);
      expect(cents('19.99 + 0.01'), 2000);
      expect(cents('33.33 + 33.33 + 33.34'), 10000);
    });
    test('rounds only the final answer, half up', () {
      expect(cents('1,250 ÷ 3'), 41667);
      expect(cents('1 ÷ 3 × 3'), 100);
      expect(cents('2 ÷ 3'), 67);
      expect(cents('0.005 × 1'), 1);
      expect(cents('1 ÷ 8'), 13);
      expect(cents('0.125 × 1'), 13);
      expect(cents('0.004 × 1'), isNull);
      expect(issue('0.004 × 1'), CalcIssue.notPositive);
    });
    test('ascii operators from a keyboard', () {
      expect(cents('250 + 120 * 2'), 49000);
      expect(cents('90 / 4'), 2250);
      expect(cents('90 - 4'), 8600);
    });
    test('unfinished input', () {
      expect(issue('250 + '), CalcIssue.unfinished);
      expect(issue('250 +'), CalcIssue.unfinished);
      expect(issue('250 + 3 ×'), CalcIssue.unfinished);
      expect(issue(''), CalcIssue.empty);
      expect(issue('   '), CalcIssue.empty);
    });
    test('divide by zero', () {
      expect(issue('5 ÷ 0'), CalcIssue.divideByZero);
      expect(issue('5 ÷ 0.00'), CalcIssue.divideByZero);
      expect(issue('1 + 5 ÷ 0'), CalcIssue.divideByZero);
    });
    test('negative and zero results', () {
      expect(issue('5 − 9'), CalcIssue.notPositive);
      expect(issue('5 − 5'), CalcIssue.notPositive);
      expect(issue('0 × 9'), CalcIssue.notPositive);
    });
    test('very large numbers', () {
      expect(cents('999,999,999,999 + 0.99'), 99999999999999);
      expect(issue('999,999,999,999 + 1'), CalcIssue.tooLarge);
      expect(issue('999,999,999,999 × 999,999,999,999'), CalcIssue.tooLarge);
      expect(cents('999,999,999,999.99'), 99999999999999);
    });
    test('trailing dot counts as the whole number', () {
      expect(cents('12. + 3'), 1500);
    });
  });

  group('readAmount', () {
    test('one number is read strictly, a sum by its answer', () {
      expect(readAmount('1,250.50'), 1250.5);
      expect(readAmount('12.'), 12);
      expect(readAmount('250 + 120'), 370);
      expect(readAmount('1,250 ÷ 3'), 416.67);
      expect(readAmount('250 + '), isNull);
      expect(readAmount('5 ÷ 0'), isNull);
      expect(readAmount('5 − 9'), isNull);
      expect(readAmount(''), isNull);
      expect(readAmount('0'), isNull);
    });
    test('answerText replaces a valid sum', () {
      expect(answerText('250 + 120 + 85'), '455');
      expect(answerText('1,250 ÷ 3'), '416.67');
      expect(answerText('250 + '), isNull);
      expect(answerText('1,000 × 1,000'), '1,000,000');
    });
  });

  group('typing', () {
    String type(String keys, {String start = ''}) {
      var text = start;
      for (final ch in keys.split('')) {
        if (ch == '<') {
          final f = formatAmountExpression(
            text.isEmpty ? '' : text.substring(0, text.length - 1),
          );
          // The field's rule: a deletion that changes nothing drops a token.
          text = f == text ? dropLastOfExpression(text) : f;
        } else {
          text = formatAmountExpression(text + ch);
        }
      }
      return text;
    }

    test('numbers group and keep the dot rules', () {
      expect(type('1234.5'), '1,234.5');
      expect(type('.5'), '0.5');
      expect(type('12.345'), '12.34');
    });
    test('operators sit between spaces', () {
      expect(type('250+120+85'), '250 + 120 + 85');
      expect(type('1234×2'), '1,234 × 2');
      expect(type('250+'), '250 + ');
    });
    test('an operator after an operator replaces it', () {
      expect(type('250+-'), '250 ' '−' ' ');
      expect(type('250+*3'), '250 × 3');
      expect(type('250+/'), '250 ÷ ');
    });
    test('an operator on an empty box does nothing', () {
      expect(type('+'), '');
      expect(type('-5'), '5');
      expect(type('*'), '');
    });
    test('backspace removes one character and leaves no odd spaces', () {
      expect(type('250+120<'), '250 + 12');
      expect(type('250+1<'), '250 + ');
      expect(type('250+1<<'), '250');
      expect(type('250+1<<<'), '25');
      expect(type('250+<'), '250');
      expect(type('1,234<'), '123');
      expect(type('250+120<<<<'), '250');
    });
    test('pasted sums are cleaned', () {
      expect(formatAmountExpression('रू 250+120'), '250 + 120');
      expect(formatAmountExpression('1,250.75 * 2'), '1,250.75 × 2');
      expect(formatAmountExpression('abc'), '');
    });
    test('a very long sum stays bounded', () {
      final long = List.filled(60, '99').join('+');
      expect(formatAmountExpression(long).length, lessThanOrEqualTo(120));
    });
  });
}
