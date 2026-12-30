import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expense/receipts.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/backup_crypto.dart';
import 'package:expense/sync/backup_receipts.dart';
import 'package:expense/widgets/backup_import.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

/// "Include receipts": photos travel in an exported backup and come back
/// under their entries, and only there.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final photo = Uint8List.fromList(
    img.encodeJpg(img.Image(width: 4, height: 6)),
  );
  final dirs = <Directory>[];

  Future<ReceiptStore> receiptStore() async {
    final dir = await Directory.systemTemp.createTemp('dhadda-backup-');
    dirs.add(dir);
    final store = ReceiptStore(Directory('${dir.path}/receipts'));
    await store.ensure();
    return store;
  }

  /// Another phone: empty entries, empty receipts folder.
  Future<(ExpenseStore, ReceiptStore)> phone() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final receipts = await receiptStore();
    ReceiptStore.debugOverride(receipts);
    return (store, receipts);
  }

  Future<String> addEntry(ExpenseStore store, String note) async {
    await store.addTransaction(
      type: 'expense',
      amount: 50,
      categoryId: 'food',
      date: DateTime(2026, 12, 1),
      note: note,
    );
    return store.transactions.firstWhere((t) => t.note == note).id;
  }

  Future<void> addPhoto(ReceiptStore receipts, String id, String name) async {
    final file = File('${receipts.incoming().path}/$name');
    await file.writeAsBytes(photo);
    await receipts.attach(id, [file.path]);
  }

  Future<String> export(ExpenseStore store) => addReceiptsToBackup(
    store.exportJson(),
    {for (final t in store.transactions) t.id},
  );

  tearDown(() async {
    ReceiptStore.debugOverride(null);
    for (final dir in dirs) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
    dirs.clear();
  });

  test('photos come back on another phone, byte for byte', () async {
    final (a, aPhotos) = await phone();
    final id = await addEntry(a, 'Tea');
    await addPhoto(aPhotos, id, 'one.jpg');
    await addPhoto(aPhotos, id, 'two.jpg');
    final backup = await export(a);

    final (b, bPhotos) = await phone();
    final msg = await importBackupPayload(b, backup);

    expect(msg, contains('Imported'));
    expect(msg, contains('2 receipts added.'));
    final paths = await bPhotos.forEntryPaths(id);
    expect(paths, hasLength(2));
    expect(receiptFileFor(paths.first, bPhotos).readAsBytesSync(), photo);
    expect(ReceiptStore.entriesWithReceipts.value, {id});
    expect(await bPhotos.incoming().list().isEmpty, isTrue);
  });

  test('an encrypted backup carries them too', () async {
    final (a, aPhotos) = await phone();
    final id = await addEntry(a, 'Tea');
    await addPhoto(aPhotos, id, 'one.jpg');
    final locked = await BackupCrypto.encrypt(await export(a), 'pass');
    expect(locked, isNot(contains(id)));

    final (b, bPhotos) = await phone();
    await importBackupPayload(b, await BackupCrypto.decrypt(locked, 'pass'));
    expect(await bPhotos.hasFor(id), isTrue);
  });

  test('importing again adds nothing; a lost photo is put back', () async {
    final (a, photos) = await phone();
    final id = await addEntry(a, 'Tea');
    await addPhoto(photos, id, 'one.jpg');
    final backup = await export(a);

    expect(
      await importBackupPayload(a, backup),
      ExpenseStore.nothingNewToImport,
    );
    expect(await photos.forEntryPaths(id), hasLength(1));

    await photos.clearAll();
    expect(
      await importBackupPayload(a, backup),
      'Imported 1 receipt from the file.',
    );
    expect(await photos.hasFor(id), isTrue);
  });

  test('only photos of live entries go out; none leaves the file as it was',
      () async {
    final (a, photos) = await phone();
    await addEntry(a, 'Tea');
    await addPhoto(photos, 'deleted-entry', 'one.jpg');
    await File('${photos.incoming().path}/undo.jpg').writeAsBytes(photo);
    expect(await export(a), a.exportJson());
  });

  test('what the app writes by itself never has photos', () async {
    final (a, photos) = await phone();
    final id = await addEntry(a, 'Tea');
    await addPhoto(photos, id, 'one.jpg');
    final backup = await export(a);
    await addEntry(a, 'Later');
    await a.deleteTransaction(id);
    await importBackupPayload(a, backup);
    for (final json in [
      a.exportJson(),
      a.exportJson(captures: false),
      a.exportSnapshotV2(),
      ...a.backups,
    ]) {
      expect(json, isNot(contains('"receipts"')));
    }
    expect(a.backups, isNotEmpty);
  });

  test('a photo that cannot be read stops the export', () async {
    final (a, photos) = await phone();
    final id = await addEntry(a, 'Tea');
    await addPhoto(photos, id, 'one.jpg');
    final files = await photos.filesFor({id});
    await expectLater(
      addReceiptsToBackup(a.exportJson(), {id}, store: _Gone(photos.root, files)),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('a hostile file writes nothing outside its entry', () async {
    final photos = await receiptStore();
    final data = base64Encode(photo);
    final added = await photos.restore(
      [
        (entryId: '..', name: 'a.jpg', data: data),
        (entryId: 'ok', name: '../a.jpg', data: data),
        (entryId: 'ok', name: r'..\a.jpg', data: data),
        (entryId: 'ok', name: '', data: data),
        (entryId: 'incoming', name: 'a.jpg', data: data),
        (entryId: 'unknown', name: 'a.jpg', data: data),
        (entryId: 'ok', name: 'text.jpg', data: base64Encode([1, 2, 3, 4])),
        (entryId: 'ok', name: 'bad.jpg', data: '***'),
        (entryId: 'ok', name: 'good.jpg', data: data),
      ],
      {'..', 'ok', 'incoming'},
    );
    expect(added, 1);
    final all = photos.root.parent
        .listSync(recursive: true)
        .whereType<File>()
        .toList();
    expect(all.single.path, endsWith('good.jpg'));
  });

  test('malformed rows and older files are read without photos', () async {
    final parts = await splitBackup(
      '{"version":1,"receipts":[1,{"entryId":"a"},{"entryId":2,"name":"b"}]}',
    );
    expect(parts.receipts, isEmpty);
    expect(parts.json, '{"version":1}');
    expect((await splitBackup('{"version":1}')).json, '{"version":1}');
    expect((await splitBackup('not "receipts" json')).json,
        'not "receipts" json');
  });
}

/// Lists photos whose files have since disappeared.
class _Gone extends ReceiptStore {
  _Gone(super.root, this.files);

  final List<ReceiptFile> files;

  @override
  Future<List<ReceiptFile>> filesFor(Set<String> entryIds) async => [
    for (final f in files)
      (entryId: f.entryId, name: f.name, path: '${f.path}.gone'),
  ];
}
