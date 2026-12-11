import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const toast = Key('undo-toast');
  var undone = 0;
  var expired = 0;
  late ScaffoldMessengerState messenger;

  Future<void> pump(WidgetTester tester, {double inset = Spacing.lg}) async {
    undone = 0;
    expired = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: SnackBarInset(
          bottom: inset,
          child: Scaffold(
            body: Builder(
              builder: (context) {
                messenger = ScaffoldMessenger.of(context);
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> offer(WidgetTester tester) async {
    AppSnackBar.undo(
      messenger,
      'Fuel deleted',
      onUndo: () => undone++,
      onExpire: () => expired++,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Undo restores and nothing is finalised', (tester) async {
    await pump(tester);
    await offer(tester);
    expect(find.text('Fuel deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((undone, expired), (1, 0));
    expect(find.byKey(toast), findsNothing);
  });

  testWidgets('leaves on its own after five seconds', (tester) async {
    await pump(tester);
    await offer(tester);
    await tester.pump(AppSnackBar.undoWindow);
    await tester.pumpAndSettle();
    expect(find.byKey(toast), findsNothing);
    expect((undone, expired), (0, 1));
  });

  testWidgets('swipes away sideways or down', (tester) async {
    for (final swipe in const [Offset(500, 0), Offset(-500, 0), Offset(0, 80)]) {
      await pump(tester);
      await offer(tester);
      await tester.fling(find.byKey(toast), swipe, 1500);
      await tester.pumpAndSettle();
      expect(find.byKey(toast), findsNothing, reason: '$swipe');
      expect((undone, expired), (0, 1), reason: '$swipe');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('sits above chrome drawn over the bottom', (tester) async {
    await pump(tester, inset: 90);
    await offer(tester);
    final screen = tester.getSize(find.byType(Scaffold)).height;
    expect(tester.getBottomLeft(find.byKey(toast)).dy, screen - 90);
  });
}
