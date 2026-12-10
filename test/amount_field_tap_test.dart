import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/form/amount_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpField(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: AmountField(controller: TextEditingController()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('digits, caption and card padding all open the keyboard', (
    tester,
  ) async {
    await pumpField(tester);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tap(find.byKey(const Key('amount-value')));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);

    // Focus is still on the field: the tap must explicitly show the IME.
    await tester.tap(find.byKey(const Key('amount-value')));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await tester.pump();
    await tester.tap(find.text('Amount'));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await tester.pump();
    final card = tester.getRect(find.byType(AppCard));
    await tester.tapAt(Offset(card.right - 8, card.top + 8));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
  });
}
