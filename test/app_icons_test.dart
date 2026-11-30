import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/widgets/menu_icons.dart';
import 'package:expense/widgets/payment_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('paymentIcon is the exact union of the old helpers', () {
    const storedTypes = [
      'cash',
      'bank',
      'card',
      'ewallet',
      'wallet',
      'other',
      'junk',
      '',
    ];

    test('each context reproduces its old helper exactly', () {
      for (final type in storedTypes) {
        expect(
          paymentIcon(type),
          paymentIconForType(type),
          reason: 'form context disagrees on "$type"',
        );
        expect(
          paymentIcon(type, menu: true),
          menuPaymentIcon(type),
          reason: 'menu context disagrees on "$type"',
        );
      }
    });

    test('ewallet: the old helpers disagree, so contexts stay distinct', () {
      expect(paymentIconForType('ewallet'), Icons.money_outlined);
      expect(
        menuPaymentIcon('ewallet'),
        Icons.account_balance_wallet_outlined,
      );
      expect(paymentIcon('ewallet'), Icons.money_outlined);
      expect(
        paymentIcon('ewallet', menu: true),
        Icons.account_balance_wallet_outlined,
      );
    });

    test('null matches the unknown-type fallback in both contexts', () {
      expect(paymentIcon(null), paymentIconForType(''));
      expect(paymentIcon(null, menu: true), menuPaymentIcon(''));
    });

    test('the old glyphs are preserved', () {
      expect(paymentIcon('cash'), Icons.money_outlined);
      expect(paymentIcon('bank'), Icons.account_balance_outlined);
      expect(paymentIcon('card'), Icons.credit_card_outlined);
      expect(paymentIcon('wallet'), Icons.account_balance_wallet_outlined);
      expect(
        paymentIcon('wallet', menu: true),
        Icons.account_balance_wallet_outlined,
      );
      expect(paymentIcon('ewallet'), Icons.money_outlined);
      expect(
        paymentIcon('ewallet', menu: true),
        Icons.account_balance_wallet_outlined,
      );
      expect(paymentIcon('other'), Icons.account_circle_outlined);
    });
  });

  group('legacy upgrade coverage', () {
    final pageGlyphs = kCategoryIconPages.expand((page) => page).toSet();

    test('every upgrade target is selectable in kCategoryIconPages', () {
      final missing = <String>[];
      for (final target in legacyUpgradeTargets) {
        if (!pageGlyphs.contains(target)) {
          missing.add('IconData(${target.codePoint.toRadixString(16)})');
        }
      }
      expect(missing, isEmpty, reason: 'missing legacy targets: $missing');
    });

    test('every kIconChoices code point upgrades to a page glyph', () {
      for (final icon in kIconChoices) {
        expect(
          pageGlyphs,
          contains(upgradeLegacyIcon(icon)),
          reason: 'legacy glyph ${icon.codePoint} has no picker tile',
        );
      }
    });

    test('unknown and non-Material icons are returned unchanged', () {
      const unknown = IconData(0x123456, fontFamily: 'MaterialIcons');
      expect(upgradeLegacyIcon(unknown), same(unknown));
      const emoji = IconData(0x1F680, fontFamily: 'AppleColorEmoji');
      expect(upgradeLegacyIcon(emoji), same(emoji));
    });

    test('default category glyphs upgrade or fall back safely', () {
      for (final category in defaultCategories()) {
        // ignore: non_const_argument_for_const_parameter
        final glyph = IconData(category.icon, fontFamily: 'MaterialIcons');
        final upgraded = upgradeLegacyIcon(glyph);
        if (identical(upgraded, glyph)) {
          // Not one of the 24 legacy codes: it renders exactly as saved.
          expect(upgraded.codePoint, category.icon);
        } else {
          // A legacy code: its upgrade must have a matching picker tile.
          expect(pageGlyphs, contains(upgraded));
        }
      }
    });
  });
}
