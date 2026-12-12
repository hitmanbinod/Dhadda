// Only the theme in use is built for the first frame; both exist after it,
// and switching modes still works.
import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('first frame has one theme, then both; switching works', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'x': 1});
    await tester.pumpWidget(const ExpenseApp());
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    // System mode on the test platform is light: only the light theme so far.
    expect(app().theme, isNotNull);
    expect(app().darkTheme, isNull);
    await tester.pump();
    expect(app().darkTheme, isNotNull);

    final store = Provider.of<ExpenseStore>(
      tester.element(find.byType(MaterialApp)),
      listen: false,
    );
    await tester.runAsync(() => store.setThemeMode('dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
    await tester.runAsync(() => store.setThemeMode('light'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.light,
    );
  });
}
