import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:expense/app_paths.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/groups.dart';
import 'package:expense/qr_cards.dart';
import 'package:expense/receipts.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/backup_receipts.dart';
import 'package:expense/widgets/backup_import.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Import backup on another phone: what never syncs (groups, QR cards and
/// every picture) has to come back from the file as well.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final day = DateTime(2026, 12, 1);
  final picture = Uint8List.fromList([9, 8, 7]);
  final original = Uint8List.fromList([6, 5, 4, 3]);

  late Directory root;
  final open = <AppDb>[];

  setUp(() => root = Directory.systemTemp.createTempSync('dhadda-phone-'));
  tearDown(() async {
    messenger.setMockMethodCallHandler(paths, null);
    QrCardStore.debugOverride(null);
    ReceiptStore.debugOverride(null);
    debugForgetDocsDir();
    for (final db in open) {
      await db.close();
    }
    open.clear();
    root.deleteSync(recursive: true);
  });

  /// A phone with folders and a real database of its own.
  Future<(ExpenseStore, AppDb, String)> phone(String name) async {
    final dir = '${root.path}/$name';
    Directory(dir).createSync();
    debugForgetDocsDir();
    messenger.setMockMethodCallHandler(paths, (_) async => dir);
    QrCardStore.debugOverride(QrCardStore(Directory('$dir/qr_cards')));
    ReceiptStore.debugOverride(ReceiptStore(Directory('$dir/receipts')));
    SharedPreferences.setMockInitialValues({});
    final db = AppDb(NativeDatabase.memory());
    open.add(db);
    final store = ExpenseStore(domainOverride: DriftDomainStore(db));
    await store.load();
    return (store, db, dir);
  }

  GroupShare share(String member, double amount) =>
      GroupShare(id: '', memberId: member, amount: amount);

  Future<String> dinner(ExpenseStore s, String group, String title) {
    final ana = s.groups.single.members.last.id;
    return s.addGroupExpense(
      groupId: group,
      title: title,
      total: 300,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: [share(kYouMemberId, 150), share(ana, 150)],
    );
  }

  Future<String> addCard(ExpenseStore s, String label) => s.addQrCard(
    label: label,
    holder: 'Binod',
    maskedRef: '12344821',
    picture: (
      image: picture,
      original: original,
      framing: (scale: 2, dx: .25, dy: .5),
    ),
  );

  test('everything comes back on another phone and stays', () async {
    final (a, _, aDir) = await phone('a');
    await a.addTransaction(
      type: 'expense',
      amount: 120,
      categoryId: 'food',
      date: day,
      note: 'Momo',
    );
    final kind = a.addGroupKind('Flatmates');
    final group = await a.addGroup('Trip', memberNames: ['Ana'], kind: kind);
    await dinner(a, group, 'Dinner');
    await a.addGroupSettlement(
      groupId: group,
      fromMemberId: a.groups.single.members.last.id,
      toMemberId: kYouMemberId,
      amount: 50,
    );
    final card = await addCard(a, 'Nabil');
    final photo = File('$aDir/avatar_1.png')..writeAsBytesSync([1, 2]);
    await a.saveProfile(
      name: 'Binod',
      style: 'photo',
      characterId: '5',
      emoji: '',
      photoPath: photo.path,
      originalPath: '/cache/picked.jpg',
      photoScale: 2,
      ring: 'coral',
    );
    final file = await backupText(a);
    // The other phone is not at hand, and neither are its files.
    Directory(aDir).deleteSync(recursive: true);

    final (b, db, bDir) = await phone('b');
    expect(await importBackupPayload(b, file), contains('Imported'));

    void check(ExpenseStore s) {
      expect(s.transactions.single.note, 'Momo');
      final g = s.groups.single;
      expect(g.toJson(), a.groups.single.toJson());
      expect(groupNetForYou(g), 100);
      final c = s.qrCards.single;
      expect(c.id, card);
      expect(c.label, 'Nabil');
      expect(c.accountNumber, '12344821');
      expect(c.isPinned, isTrue);
      expect(c.imagePath, startsWith(bDir));
      expect(File(c.imagePath).readAsBytesSync(), picture);
      final whole = QrCardStore.originalOf(c.imagePath)!;
      expect(whole.file.readAsBytesSync(), original);
      expect(whole.framing, (scale: 2.0, dx: .25, dy: .5));
    }

    check(b);
    expect(b.groupKindOf(kind).name, 'Flatmates');
    expect(b.avatarStyle, 'photo');
    expect(b.avatarPhotoPath, startsWith(bDir));
    expect(File(b.avatarPhotoPath).readAsBytesSync(), [1, 2]);
    // The editor starts from the picture that came, uncropped.
    expect(b.avatarPhotoOriginalPath, b.avatarPhotoPath);
    expect(b.avatarPhotoScale, 1);

    // In the database, not only on screen.
    final again = ExpenseStore(domainOverride: DriftDomainStore(db));
    await again.load();
    check(again);

    // The same file once more changes nothing.
    expect(
      await importBackupPayload(b, file),
      ExpenseStore.nothingNewToImport,
    );
    check(b);
    expect(
      Directory('$bDir/qr_cards').listSync(),
      hasLength(3),
      reason: 'picture, original and crop',
    );
  });

  test('what is here stays; only what is missing is added', () async {
    final (a, _, _) = await phone('a');
    final group = await a.addGroup('Trip', memberNames: ['Ana']);
    final kept = await dinner(a, group, 'Dinner');
    final gone = await dinner(a, group, 'Taxi');
    final card = await addCard(a, 'Nabil');
    await addCard(a, 'eSewa');
    final file = await backupText(a);

    // Since then: a rename, a corrected expense, a deleted one, a new one.
    await a.updateGroup(group, name: 'Pokhara');
    final e = a.groups.single.expenses.firstWhere((e) => e.id == kept);
    await a.updateGroupExpense(group, e.copyWith(title: 'Lunch'));
    await a.deleteGroupExpense(group, gone);
    final later = await dinner(a, group, 'Hotel');
    await a.updateQrCard(
      a.qrCards.first.copyWith(label: 'Nabil, new'),
      picture: (image: original, original: null, framing: null),
    );
    await a.deleteQrCard(a.qrCards.last.id);

    expect(
      await importBackupPayload(a, file),
      'Imported 2 changes from the file.',
    );
    final g = a.groups.single;
    expect(g.name, 'Pokhara');
    expect({for (final e in g.expenses) e.id: e.title}, {
      kept: 'Lunch',
      later: 'Hotel',
      gone: 'Taxi',
    });
    expect(g.members, hasLength(2));
    expect([for (final c in a.qrCards) c.label], ['Nabil, new', 'eSewa']);
    expect(
      File(a.qrCards.first.imagePath).readAsBytesSync(),
      original,
      reason: 'the newer picture of $card',
    );
    expect(File(a.qrCards.last.imagePath).readAsBytesSync(), picture);
    // The old picture of the changed card came in the file and is not kept.
    expect(
      Directory('${root.path}/a/qr_cards').listSync().whereType<File>(),
      hasLength(4),
    );
  });

  test('an import that cannot be saved changes nothing', () async {
    final (a, _, _) = await phone('a');
    await a.addGroup('Trip', memberNames: ['Ana']);
    await addCard(a, 'Nabil');
    await a.addLoan(person: 'Asha', amount: 500, date: day);
    final file = await backupText(a);

    final (b, db, bDir) = await phone('b');
    await b.addGroup('Home');
    // The cards are written last: everything before them must go back.
    await db.customStatement(
      'CREATE TRIGGER no_cards BEFORE INSERT ON qr_cards '
      "BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
    expect(
      await importBackupPayload(b, file),
      'Could not save the import. Nothing was changed.',
    );
    for (final s in [
      b,
      ExpenseStore(domainOverride: DriftDomainStore(db)),
    ]) {
      if (s != b) await s.load();
      expect(s.groups.single.name, 'Home');
      expect(s.qrCards, isEmpty);
      expect(s.loans, isEmpty);
    }
    expect(Directory('$bDir/qr_cards').listSync(), isEmpty);
  });

  test('older files and hostile names', () async {
    final (a, _, _) = await phone('a');
    await addCard(a, 'Nabil');
    // As versions before this one wrote it: no pictures.
    final old = jsonDecode(a.exportJson()) as Map<String, dynamic>;
    final (b, _, bDir) = await phone('b');
    await importBackupPayload(b, jsonEncode(old));
    expect(b.qrCards.single.label, 'Nabil');

    final (c, _, cDir) = await phone('c');
    final data = base64Encode([1]);
    (old['qrCards'] as List).single['imagePath'] = '/data/../dhadda.sqlite';
    old['qrPictures'] = [
      {'name': '../out.png', 'data': data},
      {'name': r'..\out.png', 'data': data},
      {'name': 'dhadda.sqlite', 'data': data},
      {'name': 'unused.png', 'data': data},
      {'name': 'bad.png', 'data': '***'},
      7,
    ];
    old['profilePhoto'] = {'name': '../avatar_1.png', 'data': data};
    await importBackupPayload(c, jsonEncode(old));
    expect(c.qrCards.single.imagePath, isEmpty);
    for (final dir in [bDir, cDir]) {
      expect(
        Directory(dir).listSync(recursive: true).whereType<File>(),
        isEmpty,
      );
    }
  });

  test('group types: names and icons survive either way round', () {
    const mine = GroupKind(id: 'x', name: 'Club', icon: 0, color: 1);
    const theirs = GroupKind(id: 'y', name: 'Flat', icon: 0, color: 2);
    final trip = kDefaultGroupKinds.first;
    List<String> ids(List<GroupKind> k) => [for (final v in k) v.id];

    expect(mergeGroupKinds([], [], {trip.id}), isEmpty);
    expect(ids(mergeGroupKinds([], [theirs, kOtherGroupKind], {trip.id})), [
      'y',
      trip.id,
      kGroupOther,
    ]);
    expect(ids(mergeGroupKinds([mine, kOtherGroupKind], [theirs], {})), [
      'x',
      'y',
      kGroupOther,
    ]);
    expect(ids(mergeGroupKinds([mine, kOtherGroupKind], [], {trip.id})), [
      'x',
      trip.id,
      kGroupOther,
    ]);
  });
}
