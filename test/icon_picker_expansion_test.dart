// The expanded pickers: 4 new category/event icon pages, 1 new account page
// and 4 new emoji pages. Stored values must keep resolving unchanged.
import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/widgets/emoji_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const marker = IconData(0x10FFFF, fontFamily: 'MaterialIcons');

  test('category icon pages: 4 of 10 then 4 of 12, no duplicates', () {
    expect(kCategoryIconPages.length, 8);
    for (var i = 0; i < 4; i++) {
      expect(kCategoryIconPages[i].length, 10);
    }
    for (var i = 4; i < 8; i++) {
      expect(kCategoryIconPages[i].length, 12);
    }
    final all = kCategoryIconPages.expand((p) => p).map((i) => i.codePoint);
    expect(all.length, 88);
    expect(all.toSet().length, 88);
  });

  test('every new category icon round-trips through resolveStoredIcon', () {
    for (final page in kCategoryIconPages.skip(4)) {
      for (final icon in page) {
        final code = icon.codePoint;
        expect(resolveStoredIcon(code, fallback: marker).codePoint, code);
        expect(upgradeLegacyIcon(icon).codePoint, code);
        final category = Category(
          id: 'p',
          name: 'P',
          icon: code,
          color: kColorChoices.first,
        );
        final project = Project(id: 'p', name: 'P', created: 0, icon: code);
        expect(category.iconData.codePoint, code);
        expect(project.iconData.codePoint, code);
        expect(category.icon, code);
      }
    }
  });

  test('existing category pages keep their glyphs and resolve unchanged', () {
    expect(kCategoryIconPages[0].first, Icons.restaurant_outlined);
    expect(kCategoryIconPages[1][3], Icons.train_outlined);
    expect(kCategoryIconPages[3].last, Icons.category_outlined);
    for (final page in kCategoryIconPages.take(4)) {
      for (final icon in page) {
        expect(
          resolveStoredIcon(icon.codePoint, fallback: marker).codePoint,
          icon.codePoint,
        );
      }
    }
  });

  test('account icons: five pages of ten, new named keys resolve', () {
    expect(kAccountIconPages.length, 5);
    for (final page in kAccountIconPages) {
      expect(page.length, 10);
    }
    const expected = {
      'bank': Icons.account_balance_outlined,
      'savings': Icons.savings_outlined,
      'shop': Icons.storefront_outlined,
      'family': Icons.family_restroom_outlined,
      'office': Icons.business_center_outlined,
      'property': Icons.real_estate_agent_outlined,
      'exchange': Icons.currency_exchange_outlined,
      'farm': Icons.agriculture_outlined,
      'shares': Icons.show_chart_outlined,
      'lending': Icons.handshake_outlined,
    };
    expect(kAccountIconPages[4].map((e) => e.key).toList(),
        expected.keys.toList());
    for (final e in expected.entries) {
      expect(accountIconDataForKey(e.key), e.value);
      expect(accountIconCodePoint(e.key), e.value.codePoint);
      expect(resolveStoredIcon(e.value.codePoint, fallback: marker),
          e.value);
    }
    final keys = kAccountIconChoices.map((e) => e.key).toList();
    expect(keys.toSet().length, 50);
    // Existing keys keep their glyphs.
    expect(accountIconDataForKey('wallet'),
        Icons.account_balance_wallet_outlined);
    expect(accountIconDataForKey('trending_up'), Icons.trending_up);
    expect(accountIconDataForKey(kAccountIconBusiness),
        Icons.work_outline_rounded);
    // Account glyphs are unique so every tile is distinguishable.
    expect(
      kAccountIconChoices.map((e) => e.value.codePoint).toSet().length,
      50,
    );
  });

  test('emoji pages: eight of ten, unique, old pages unchanged', () {
    expect(kEmojiPages.length, 8);
    for (final page in kEmojiPages) {
      expect(page.length, 10);
    }
    final all = kEmojiPages.expand((p) => p).toList();
    expect(all.toSet().length, 80);
    expect(kEmojiPages[0].first, '🚀');
    expect(kEmojiPages[3].last, '⚡');
    expect(kEmojiPages[4].first, '💵');
    expect(kEmojiPages[7].last, '🛕');
    expect(orderedEmoji(const []).length, 80);
  });
}
