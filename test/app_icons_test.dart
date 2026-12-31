import 'dart:io';

import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/dhadda_icons.g.dart';
import 'package:expense/widgets/app_icon.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:expense/widgets/group_widgets.dart';
import 'package:expense/theme/icon_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the app draws its own icon set', () {
    final storable = <IconData>{
      ...kIconChoices,
      ...kCategoryIconPages.expand((page) => page),
      for (final choice in kAccountIconChoices) choice.value,
      for (final key in kBillIconKeys) accountIconDataForKey(key)!,
      for (final key in [
        kAccountIconPersonal,
        kAccountIconBusiness,
        kAccountIconAll,
      ])
        accountIconDataForKey(key)!,
      for (final type in ['cash', 'bank', 'card', 'wallet', 'other'])
        paymentIcon(type),
      for (final c in [...defaultCategories(), ...defaultIncomeCategories()])
        c.iconData,
    };

    test('every icon that can be stored has a drawing, always solid', () {
      for (final icon in storable) {
        final drawn = renderIcon(icon);
        expect(drawn.fontFamily, DhaddaIcons.family, reason: '$icon');
        expect(kDhaddaSolid.containsKey(drawn.codePoint), isFalse);
        expect(renderIcon(drawn), drawn, reason: 'drawing twice is the same');
      }
    });

    test('no two icons in the category picker look the same', () {
      final all = kCategoryIconPages.expand((page) => page).toList();
      expect(all.map(renderIcon).toSet(), hasLength(all.length));
    });

    test('what a picker or group type stores is never a drawing', () {
      for (final icon in storable) {
        expect(
          storedIconFor('code:${icon.codePoint}').fontFamily,
          'MaterialIcons',
        );
      }
      for (final id in [
        kGroupTrip,
        kGroupHome,
        kGroupCouple,
        'family',
        'friends',
        'office',
        'party',
        kGroupOther,
        'custom',
      ]) {
        final kind = GroupKind(id: id, name: id, color: 0);
        expect(groupKindIcon(kind).fontFamily, 'MaterialIcons', reason: id);
      }
    });

    test('no two built-in group types share a drawing', () {
      final drawn = {
        for (final id in [
          kGroupTrip,
          kGroupHome,
          kGroupCouple,
          'family',
          'friends',
          'office',
          'party',
          kGroupOther,
        ])
          renderIcon(groupKindIcon(GroupKind(id: id, name: id, color: 0))),
      };
      expect(drawn, hasLength(8));
    });

    testWidgets('an action is a line, and solid on a tinted tile', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Column(
            children: [
              AppIcon(AppIcons.lock),
              AppIconTile(
                style: AppIconTiles.medium,
                child: AppIcon(AppIcons.lock),
              ),
            ],
          ),
        ),
      );
      expect(find.byIcon(DhaddaIcons.lockOutline), findsOneWidget);
      expect(find.byIcon(DhaddaIcons.lockOutlineSolid), findsOneWidget);
    });

    test('screens and widgets take their icons from the shared set', () {
      // Files that name Material icons because those are what is stored.
      const stored = {
        'app_icons.dart',
        'dhadda_icons.g.dart',
        'models.dart',
        'insight_data.dart',
        'account_icon.dart',
        'account_switcher_sheet.dart',
        'category_icon.dart',
        'form_sheet.dart',
        'goal_card.dart',
        'group_widgets.dart',
        'lan_store_adapter.dart',
      };
      final raw = RegExp(r'(?<!\w)Icons\.\w+');
      for (final file
          in Directory('lib').listSync(recursive: true).whereType<File>()) {
        final name = file.uri.pathSegments.last;
        if (!name.endsWith('.dart') || stored.contains(name)) continue;
        expect(raw.allMatches(file.readAsStringSync()), isEmpty, reason: name);
      }
    });
  });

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
