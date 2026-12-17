import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A photo avatar whose file is gone (restored backup, another install)
/// shows the initial instead of an empty ring.
void main() {
  testWidgets('missing photo falls back to the initial', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: const Scaffold(
          body: Center(
            child: ProfileAvatar(
              name: 'Binod',
              size: 40,
              style: 'photo',
              photoPath: 'Z:/no/such/avatar.jpg',
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('B'), findsOneWidget);
  });
}
