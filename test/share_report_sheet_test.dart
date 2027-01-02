// The share card: what it shows, and where Save and Share send the file.
import 'dart:async';
import 'dart:io';

import 'package:expense/models.dart';
import 'package:expense/report/share_report_sheet.dart';
import 'package:expense/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'looks_support.dart';

const _save = MethodChannel('expense/backup');
const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
const _paths = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  setUpAll(loadAppFonts);

  late Directory cache;
  late List<(Map<Object?, Object?>, Uint8List)> saves;
  late List<Map<Object?, Object?>> shares;
  late Future<Object?> Function() onSave;
  late Future<Object?> Function() onShare;

  Future<ExpenseStore> open(
    WidgetTester tester, {
    Size size = const Size(393, 873),
    double textScale = 1,
    bool group = false,
  }) async {
    saves = [];
    shares = [];
    onSave = () async => true;
    onShare = () async => 'com.whatsapp';
    cache = Directory.systemTemp.createTempSync('dhadda-share-');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_paths, (_) async => cache.path);
    messenger.setMockMethodCallHandler(_save, (call) {
      final args = call.arguments as Map<Object?, Object?>;
      saves.add((args, File(args['path']! as String).readAsBytesSync()));
      return onSave();
    });
    messenger.setMockMethodCallHandler(_shareChannel, (call) {
      shares.add(call.arguments as Map<Object?, Object?>);
      return onShare();
    });
    addTearDown(() {
      for (final channel in [_paths, _save, _shareChannel]) {
        messenger.setMockMethodCallHandler(channel, null);
      }
      cache.deleteSync(recursive: true);
    });
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    late ExpenseStore store;
    await tester.runAsync(() async {
      store = ExpenseStore();
      await store.load();
      await store.addProject('Pokhara trip', '');
    });
    final event = store.projects.single;
    store.transactions = [
      for (var i = 0; i < 30; i++)
        Txn(
          id: 't$i',
          type: 'expense',
          amount: 100.0 + i,
          categoryId: 'food',
          date: DateTime(2026, 9, 1 + i, 9).millisecondsSinceEpoch,
          note: 'Entry $i',
          mode: 'cash',
          projectId: event.id,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: reportTheme(store),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => group
                    ? shareGroup(
                        context,
                        store,
                        const Group(
                          id: 'g',
                          name: 'Flat',
                          createdAt: 0,
                          members: [GroupMember(id: kYouMemberId, name: 'You')],
                        ),
                      )
                    : shareEvent(context, store, event),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await work(tester);
    return store;
  }

  final share = find.byKey(const Key('report-share'));
  final save = find.byKey(const Key('report-save'));
  final never = find.byKey(const Key('never'));

  for (final pdf in [false, true]) {
    final what = pdf ? 'PDF' : 'Image';
    final name = 'dhadda-pokhara-trip.${pdf ? 'pdf' : 'png'}';
    final start = pdf ? '%PDF' : '\u0089PNG';

    testWidgets('$what saves to the phone, and no copy stays', (tester) async {
      await open(tester);
      await tester.tap(find.text(what));
      await work(tester);
      await tester.tap(save);
      await work(tester, until: () => find.text('$what saved.'));
      final (args, bytes) = saves.single;
      expect(args['name'], name);
      expect(args['mime'], pdf ? 'application/pdf' : 'image/png');
      expect(String.fromCharCodes(bytes.take(4)), start);
      await tester.pumpAndSettle();
      expect(share, findsNothing);
      expect(cache.listSync(recursive: true).whereType<File>(), isEmpty);
    });

    testWidgets('$what goes to the share screen under its name', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text(what));
      await work(tester);
      await tester.tap(share);
      await work(tester, until: () => shares.isEmpty ? never : null);
      final path = (shares.single['paths']! as List).single as String;
      expect(path, endsWith(name));
      await work(tester);
      await tester.pumpAndSettle();
      expect(share, findsNothing);
    });
  }

  testWidgets('going back from the Save screen keeps the card', (tester) async {
    await open(tester);
    onSave = () async => false;
    await tester.tap(save);
    await work(tester, until: () => saves.isEmpty ? never : null);
    await work(tester);
    expect(find.text('Share event'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // And it can be used again.
    onSave = () async => true;
    await tester.tap(save);
    await work(tester, until: () => find.text('Image saved.'));
    expect(saves, hasLength(2));
  });

  testWidgets('a place that refuses the file is told', (tester) async {
    await open(tester);
    onSave = () async => throw PlatformException(code: 'BACKUP');
    await tester.tap(save);
    await work(
      tester,
      until: () => find.text('Could not save it there. Try another folder.'),
    );
  });

  testWidgets('no Save screen: it is shared instead', (tester) async {
    await open(tester);
    onSave = () async => throw PlatformException(code: 'NO_PICKER');
    await tester.tap(save);
    await work(tester, until: () => shares.isEmpty ? never : null);
    expect(shares, hasLength(1));
  });

  testWidgets('a second tap does nothing while the first works', (
    tester,
  ) async {
    await open(tester);
    final wait = Completer<Object?>();
    onSave = () => wait.future;
    await tester.tap(save);
    await tester.pump();
    expect(find.text('Preparing…'), findsOneWidget);
    await tester.tap(save, warnIfMissed: false);
    await tester.tap(share, warnIfMissed: false);
    await work(tester, until: () => saves.isEmpty ? never : null);
    wait.complete(true);
    await work(tester, until: () => find.text('Image saved.'));
    expect(saves, hasLength(1));
    expect(shares, isEmpty);
  });

  testWidgets('closing the card midway stops it, with no error', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('PDF'));
    await work(tester);
    await tester.tap(save);
    await tester.pump();
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
    await work(tester);
    expect(find.text('Share event'), findsNothing);
    expect(saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text: Copy takes the place of Save', (tester) async {
    await open(tester);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.text('Copy'));
    await work(tester, until: () => find.text('Copied.'));
    expect(copied, contains('Pokhara trip'));
  });

  testWidgets('a group opens the same card', (tester) async {
    await open(tester, group: true);
    expect(find.text('Share group'), findsOneWidget);
    for (final tab in ['PDF', 'Text', 'Image']) {
      await tester.tap(find.text(tab));
      await work(tester);
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await open(tester, size: const Size(320, 568), textScale: 1.6);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(share);
    expect(share.hitTestable(), findsOneWidget);
  });
}

/// Lets real work (drawing, files) go on until [until] is there, or for a
/// moment when nothing is waited for.
Future<void> work(WidgetTester tester, {Finder? Function()? until}) async {
  for (var i = 0; i < (until == null ? 6 : 150); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (until != null) {
      final wanted = until();
      if (wanted == null || wanted.evaluate().isNotEmpty) return;
    }
  }
  if (until != null) fail('Not there in time: ${until()}');
}
