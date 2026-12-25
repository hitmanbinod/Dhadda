import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget sheet() => MaterialApp(
    theme: AppTheme.build(Colors.indigo, Brightness.dark),
    home: Scaffold(
      resizeToAvoidBottomInset: false,
      body: Align(
        alignment: Alignment.bottomCenter,
        child: FormSheetShell(
          title: 'New bill',
          footer: FormSheetFooter(
            cta: 'Create',
            enabled: true,
            onSave: () {},
            saveKey: const Key('save'),
          ),
          children: [for (var i = 0; i < 12; i++) const SizedBox(height: 56)],
        ),
      ),
    ),
  );

  void size(WidgetTester tester, Size size, double keyboard) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
  }

  testWidgets('the footer stays above the keyboard', (tester) async {
    size(tester, const Size(400, 860), 340);
    await tester.pumpWidget(sheet());

    expect(
      tester.getRect(find.byKey(const Key('save'))).bottom,
      lessThanOrEqualTo(860 - 340),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('with little room the footer scrolls with the body', (
    tester,
  ) async {
    size(tester, const Size(800, 380), 200);
    await tester.pumpWidget(sheet());
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('save')));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const Key('save'))).bottom,
      lessThanOrEqualTo(380 - 200),
    );
  });
}
