import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:expense/scroll_capture.dart';

void main() {
  testWidgets('long screenshot bridge finds the visible vertical list', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            key: const Key('longshot-list'),
            itemCount: 40,
            itemExtent: 80,
            itemBuilder: (_, index) => Text('Row $index'),
          ),
        ),
      ),
    );

    final scrollable = scrollCapture.findActiveScrollable();
    expect(scrollable, isNotNull);
    expect(scrollable!.position.axisDirection, AxisDirection.down);
    expect(scrollable.position.extentAfter, greaterThan(0));
  });

  testWidgets('words at the centre of the page do not stop it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView.builder(
            itemCount: 40,
            itemExtent: 80,
            // Letters over the whole row, so the centre is always on one.
            itemBuilder: (_, _) =>
                Text('w' * 40, style: const TextStyle(fontSize: 40, height: 1)),
          ),
        ),
      ),
    );
    expect(scrollCapture.findActiveScrollable(), isNotNull);
  });
}
