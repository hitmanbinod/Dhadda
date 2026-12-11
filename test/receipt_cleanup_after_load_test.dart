// The orphan-receipt cleanup must wait for the store to load: before that the
// entry list is empty and every receipt folder would look orphaned.
import 'dart:io';

import 'package:expense/main.dart';
import 'package:expense/receipts.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records the live-id set each cleanup was given.
class _RecordingReceipts extends ReceiptStore {
  _RecordingReceipts(super.root);

  final List<Set<String>> calls = [];

  @override
  Future<int> cleanOrphans(Set<String> liveEntryIds) {
    calls.add({...liveEntryIds});
    return super.cleanOrphans(liveEntryIds);
  }
}

void main() {
  late Directory root;
  late _RecordingReceipts receipts;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dhadda-cleanup-load-');
    receipts = _RecordingReceipts(root);
    await receipts.ensure();
    ReceiptStore.debugOverride(receipts);
  });

  tearDown(() async {
    ReceiptStore.debugOverride(null);
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  Future<void> attach(String entryId) async {
    final f = File('${receipts.incoming().path}/$entryId.jpg')
      ..writeAsBytesSync([1, 2, 3]);
    await receipts.attach(entryId, [f.path]);
  }

  testWidgets('the shell cleans receipts only after the store has loaded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    // Seed one saved entry, then start over with a store that has not loaded.
    final seed = ExpenseStore();
    await seed.load();
    await seed.addTransaction(
      type: 'expense',
      amount: 10,
      categoryId: 'food',
      date: DateTime(2026, 11, 4, 12),
      id: 'live',
    );
    await tester.runAsync(() async {
      await attach('live');
      await attach('gone');
    });

    final store = ExpenseStore();
    expect(store.loaded, isFalse);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    // Not loaded yet: no cleanup may run, and nothing may be deleted.
    expect(receipts.calls, isEmpty);
    expect(Directory('${root.path}/live').existsSync(), isTrue);
    expect(Directory('${root.path}/gone').existsSync(), isTrue);

    await store.load();
    // The cleanup runs in the test zone on real file I/O: alternate real time
    // with pumps until it finishes.
    for (var i = 0; i < 40; i++) {
      if (!Directory('${root.path}/gone').existsSync()) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(store.transactions.map((t) => t.id), ['live']);
    expect(receipts.calls, [
      {'live'},
    ]);
    expect(Directory('${root.path}/live').existsSync(), isTrue);
    expect(Directory('${root.path}/gone').existsSync(), isFalse);

    // Unmount so the shell's timers and listeners are gone.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
