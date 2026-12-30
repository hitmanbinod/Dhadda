import 'dart:io';

import 'package:expense/sync/backup_save.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Export backup opens the Save screen with the whole file, says how it went
/// and leaves no copy behind.
void main() {
  const save = MethodChannel('expense/backup');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory cache;

  setUp(() => cache = Directory.systemTemp.createTempSync('dhadda-save-'));
  tearDown(() => cache.deleteSync(recursive: true));

  Future<Map<Object?, Object?>> run(
    WidgetTester tester,
    Future<Object?> Function() answer,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(paths, (_) async => cache.path);
    final sent = <Object?, Object?>{};
    messenger.setMockMethodCallHandler(save, (call) {
      final args = call.arguments as Map<Object?, Object?>;
      sent
        ..addAll(args)
        ..['text'] = File(args['path']! as String).readAsStringSync();
      return answer();
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(save, null);
    });
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => saveBackup(context, '{"note":"चिया"}', 'dhadda-2026-12-30.json'),
    );
    await tester.pump();
    expect(cache.listSync(recursive: true).whereType<File>(), isEmpty);
    return sent;
  }

  testWidgets('saved', (tester) async {
    final sent = await run(tester, () async => true);
    expect(sent['name'], 'dhadda-2026-12-30.json');
    expect(sent['mime'], 'application/json');
    expect(sent['text'], '{"note":"चिया"}');
    expect(find.text('Backup saved.'), findsOneWidget);
  });

  testWidgets('cancelled: nothing to say', (tester) async {
    await run(tester, () async => false);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a place that refuses the file is told', (tester) async {
    await run(tester, () async => throw PlatformException(code: 'BACKUP'));
    expect(
      find.text('Could not save the backup there. Try another folder.'),
      findsOneWidget,
    );
  });
}
