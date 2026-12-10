// The receipt index lets History show the receipt mark without touching the
// disk while scrolling. It must match what is on disk after every change.
import 'dart:io';

import 'package:expense/receipts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late ReceiptStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dhadda-receipt-index-');
    store = ReceiptStore(root);
    await store.ensure();
    ReceiptStore.debugOverride(store);
  });

  tearDown(() async {
    ReceiptStore.debugOverride(null);
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  String capture(String name) {
    final f = File('${store.incoming().path}/$name');
    f.writeAsBytesSync([1, 2, 3]);
    return f.path;
  }

  Set<String> index() => ReceiptStore.entriesWithReceipts.value;

  test('ensureIndex finds entries already on disk, not empty folders',
      () async {
    await store.attach('a', [capture('1.jpg')]);
    await Directory('${root.path}/empty').create();
    ReceiptStore.debugOverride(store); // forget what attach marked
    expect(index(), isEmpty);
    await ReceiptStore.ensureIndex();
    expect(index(), {'a'});
  });

  test('attach, removeOne, removeEntry keep the index in step', () async {
    final saved = await store.attach('a', [capture('1.jpg'), capture('2.jpg')]);
    await store.attach('b', [capture('3.jpg')]);
    expect(index(), {'a', 'b'});

    await store.removeOne(saved.first);
    expect(index(), {'a', 'b'}, reason: 'a still has one receipt');
    await store.removeOne(saved.last);
    expect(index(), {'b'});

    await store.removeEntry('b');
    expect(index(), isEmpty);
  });

  test('cleanOrphans and clearAll drop entries from the index', () async {
    await store.attach('live', [capture('1.jpg')]);
    await store.attach('gone', [capture('2.jpg')]);
    await store.cleanOrphans({'live'});
    expect(index(), {'live'});

    await store.clearAll();
    expect(index(), isEmpty);
  });

  test('an attach with no files does not mark the entry', () async {
    await store.attach('a', ['${root.path}/missing.jpg']);
    expect(index(), isEmpty);
  });
}
