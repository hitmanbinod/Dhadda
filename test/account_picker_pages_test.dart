// Icon/emoji pages and the emoji keyword search shared by the account and
// avatar editors.
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/emoji_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keyword search spans all 40 emoji', () {
    expect(searchEmoji('wallet'), contains('💰'));
    expect(searchEmoji('money'), contains('💰'));
    expect(searchEmoji('cash'), contains('💰'));
    expect(searchEmoji('home'), contains('🏠'));
    expect(searchEmoji('house'), contains('🏠'));
    expect(searchEmoji('fox'), contains('🦊'));
    expect(searchEmoji('animal'), contains('🦊'));
    expect(searchEmoji('cute'), contains('🐼'));
    expect(searchEmoji('car'), contains('🚗'));
    expect(searchEmoji('travel'), contains('🚗'));
    expect(searchEmoji('transport'), contains('🚗'));
    expect(searchEmoji('nothing-matches-this'), isEmpty);
    expect(kEmojiPages.length, 4);
    expect(kEmojiPages.expand((p) => p).toSet().length, 40);
    expect(orderedEmoji(['🦊', '🚀']).take(2).toList(), ['🦊', '🚀']);
    expect(orderedEmoji(['🦊']).length, 40);
  });

  testWidgets('search collapses paging; clearing restores the pages', (
    tester,
  ) async {
    String selected = '';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(
        body: SizedBox(
          height: 500,
          child: EmojiPicker(
            selected: selected,
            onSelected: (emoji) => selected = emoji,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(PageView), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('account-emoji-search')),
      'animal',
    );
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsNothing);
    expect(find.byKey(const Key('account-emoji-🦊')), findsOneWidget);

    await tester.tap(find.byKey(const Key('account-emoji-search-clear')));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    expect(find.byKey(const Key('account-emoji-🚀')), findsOneWidget);
  });
}
