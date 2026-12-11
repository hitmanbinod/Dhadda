import 'dart:io';

import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/receipt_field.dart';
import 'package:expense/widgets/receipt_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Looking at a receipt must not bring the keyboard back when it closes.
void main() {
  Future<void> pump(WidgetTester tester, Widget below) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [const TextField(autofocus: true), below]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  }

  testWidgets('closing the viewer leaves the keyboard down', (tester) async {
    final photo = File('${Directory.systemTemp.path}/dhadda-kb.jpg')
      ..writeAsBytesSync([0]);
    addTearDown(() {
      if (photo.existsSync()) photo.deleteSync();
    });
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showReceiptViewer(context, [photo.path]),
          child: const Text('view'),
        ),
      ),
    );

    // An absolute path still asks for the receipt store, which is real I/O.
    await tester.runAsync(() async {
      await tester.tap(find.text('view'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('adding a photo drops the field being typed in', (tester) async {
    await pump(tester, ReceiptField(initial: const [], onChanged: (_) {}));

    await tester.tap(find.byKey(const Key('receipt-gallery')));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
