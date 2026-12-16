// Emoji paging: four curated pages, recents first, and no search field.
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/emoji_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the curated set fills eight pages and recents come first', () {
    expect(kEmojiPages.length, 8);
    expect(kEmojiPages.expand((p) => p).toSet().length, 80);
    expect(orderedEmoji(['🦊', '🚀']).take(2).toList(), ['🦊', '🚀']);
    expect(orderedEmoji(['🦊']).length, 80);
  });

  testWidgets('picker shows pages directly, without a search field', (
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
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const Key('account-emoji-🚀')), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-emoji-🚀')));
    await tester.pumpAndSettle();
    expect(selected, '🚀');
    expect(tester.takeException(), isNull);
  });
}
