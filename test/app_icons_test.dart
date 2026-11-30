import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('paymentIcon maps every stored type', () {
    test('cash uses payments_outlined', () {
      expect(paymentIcon('cash'), Icons.payments_outlined);
    });

    test('bank, card and other keep their glyphs', () {
      expect(paymentIcon('bank'), Icons.account_balance_outlined);
      expect(paymentIcon('card'), Icons.credit_card_outlined);
      expect(paymentIcon('other'), Icons.account_circle_outlined);
    });

    test('wallet and ewallet share the AccountIcon wallet glyph', () {
      expect(paymentIcon('wallet'), Icons.account_balance_wallet_outlined);
      expect(paymentIcon('ewallet'), Icons.account_balance_wallet_outlined);
    });

    test('unknown and null fall back to payments_outlined', () {
      expect(paymentIcon('junk'), Icons.payments_outlined);
      expect(paymentIcon(''), Icons.payments_outlined);
      expect(paymentIcon(null), Icons.payments_outlined);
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
