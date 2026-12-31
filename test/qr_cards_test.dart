// Part 3 — QR cards: backup round-trip, pin rules and the guarded v9 -> v10
// schema upgrade. VM-only for the SQLite case.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

Future<ExpenseStore> _freshStore(Directory dir) async {
  SharedPreferences.setMockInitialValues({});
  QrCardStore.debugOverride(QrCardStore(dir));
  final store = ExpenseStore();
  await store.load();
  return store;
}

final QrPicture _plain = (
  image: Uint8List.fromList(const [1, 2, 3]),
  original: null,
  framing: null,
);

Future<String> _add(ExpenseStore store, String label) => store.addQrCard(
      label: label,
      holder: 'Binod',
      maskedRef: '•••• 4521',
      picture: _plain,
    );

void main() {
  tearDown(() => QrCardStore.debugOverride(null));

  group('model and backup', () {
    test('a card round-trips through JSON', () {
      final card = QrCard(
        id: 'q1',
        label: 'Savings · Nabil Bank',
        holder: 'Binod',
        maskedRef: '•••• 4521',
        imagePath: '/private/q1.png',
        isPinned: true,
        createdAt: 1234,
      );
      final decoded = QrCard.fromJson(jsonDecode(jsonEncode(card.toJson())));
      expect(decoded.label, card.label);
      expect(decoded.subtitle, 'Binod · •••• 4521');
      expect(decoded.isPinned, isTrue);
    });

    test('old backups without QR cards decode to an empty list', () {
      final old = {
        'version': 1,
        'updatedAt': '2026-01-01T00:00:00.000Z',
        'deviceId': 'd',
        'deviceName': 'phone',
        'categories': [],
        'transactions': [],
        'loans': [],
        'projects': [],
      };
      expect(Snapshot.fromJson(old).qrCards, isEmpty);
    });

    test('export/import carries cards and keeps one pinned', () async {
      final dir = await Directory.systemTemp.createTemp('dhadda-qr-backup-');
      try {
        final store = await _freshStore(dir);
        await _add(store, 'First');
        final json = store.exportJson();
        expect(jsonDecode(json)['qrCards'], hasLength(1));

        final restored = await _freshStore(dir);
        final message = await restored.importSnapshotString(json, force: true);
        expect(message, isNot('Could not read that file.'));
        expect(restored.qrCards.single.label, 'First');
        expect(restored.qrCards.single.isPinned, isTrue);

        final legacy = jsonDecode(json) as Map<String, dynamic>;
        legacy.remove('qrCards');
        final old = await _freshStore(dir);
        await old.importSnapshotString(jsonEncode(legacy), force: true);
        expect(old.qrCards, isEmpty);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('pin rules', () {
    test('first card pins, several can be, deleting the last pinned one pins the next',
        () async {
      final dir = await Directory.systemTemp.createTemp('dhadda-qr-pins-');
      try {
        final store = await _freshStore(dir);
        final a = await _add(store, 'A');
        final b = await _add(store, 'B');
        expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), [a]);

        await store.pinQrCard(b);
        expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), [a, b]);
        await store.unpinQrCard(a);
        expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), [b]);

        // Undo of a pinned card leaves the other pins alone.
        final card = store.qrCards.firstWhere((c) => c.id == b);
        await store.pinQrCard(a);
        await store.deleteQrCard(b, keepImage: true);
        await store.restoreQrCard(card, index: 1);
        expect(store.qrCards.where((c) => c.isPinned).map((c) => c.id), [a, b]);
        await store.unpinQrCard(a);

        await store.deleteQrCard(b);
        expect(store.qrCards.single.id, a);
        expect(store.qrCards.single.isPinned, isTrue);
        expect(File('$dir${Platform.pathSeparator}$b.png').exists(),
            completion(isFalse));
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('schema upgrade', () {
    test('v9 database upgrades to v10, creating qr_cards and keeping data',
        () async {
      final dir = await Directory.systemTemp.createTemp('dhadda-qr-db-');
      final file = File('${dir.path}/app.sqlite');
      try {
        final fresh = AppDb(NativeDatabase(file));
        final backend = DriftDomainStore(fresh);
        await backend.replaceAll(
          DomainData(
            categories: [
              Category(
                id: 'c1',
                name: 'Food',
                icon: 0,
                color: 0,
                budget: 0,
              ),
            ],
            transactions: [
              Txn(
                id: 't1',
                type: 'expense',
                amount: 12.5,
                categoryId: 'c1',
                date: 1234,
                note: 'keep me',
                mode: 'cash',
                projectId: '',
              ),
            ],
            loans: const [],
            projects: const [],
          ),
        );
        await fresh.close();

        final raw = sqlite3.sqlite3.open(file.path);
        raw.execute('DROP TABLE IF EXISTS qr_cards');
        raw.execute('PRAGMA user_version = 9');
        raw.close();

        expect(AppDb.dbSchemaVersion, 17);
        final upgraded = AppDb(NativeDatabase(file));
        final data = await DriftDomainStore(upgraded).loadDomain();
        expect(data.transactions.single.note, 'keep me');
        expect(data.categories.single.name, 'Food');
        expect(data.qrCards, isEmpty);

        final rows = await upgraded.customSelect(
          "SELECT name FROM sqlite_master WHERE type='table'",
        ).get();
        expect(
          rows.map((r) => r.read<String>('name')),
          contains('qr_cards'),
        );
        await upgraded.close();
      } finally {
        for (var i = 0; i < 20; i++) {
          try {
            if (await dir.exists()) await dir.delete(recursive: true);
            break;
          } catch (_) {
            await Future.delayed(const Duration(milliseconds: 100));
          }
        }
      }
    });
  });
}
