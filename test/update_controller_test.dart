import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:expense/updates/update_controller.dart';
import 'package:expense/updates/update_download.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'update_support.dart';

void main() {
  late Directory dir;
  late HttpServer server;
  late FakePlatform platform;
  late DateTime now;
  late int asked;
  late String version;
  late bool wrongFile;
  late bool busy;
  late bool packed;
  late bool packedMissing;
  final body = Uint8List.fromList(List.generate(200000, (i) => i * 31 % 256));
  final small = gzip.encode(body);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('dhadda_update');
    platform = FakePlatform(folder: '${dir.path}/update');
    now = DateTime(2027, 1, 10, 9);
    asked = 0;
    version = '9.1.0';
    wrongFile = false;
    busy = false;
    packed = false;
    packedMissing = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // Laid out like GitHub: "latest" sends on to the release's own files.
    server.listen((r) async {
      final res = r.response;
      final files = '/releases/download/v$version';
      final path = r.uri.path;
      if (busy) {
        asked++;
        res.statusCode = HttpStatus.tooManyRequests;
      } else if (path == '/releases/latest/download/update.json') {
        asked++;
        res.statusCode = HttpStatus.found;
        res.headers.set('location', '$files/update.json');
      } else if (path == '$files/update.json') {
        res.write(
          jsonEncode({
            'version': version,
            'notes': [
              {'title': 'Better', 'caption': 'Much better.'},
            ],
            'files': [
              {
                'name': 'dhadda-v$version-arm64-v8a.apk',
                'size': body.length,
                'sha256': '${sha256.convert(body)}',
                if (packed)
                  'packed': {
                    'size': small.length,
                    'sha256': '${sha256.convert(small)}',
                  },
              },
            ],
          }),
        );
      } else if (path == '$files/dhadda-v$version-arm64-v8a.apk') {
        res.add(wrongFile ? Uint8List(body.length) : body);
      } else if (!packedMissing &&
          path == '$files/dhadda-v$version-arm64-v8a.apk.gz') {
        res.add(small);
      } else {
        res.statusCode = HttpStatus.notFound;
      }
      await res.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  UpdateController make() => UpdateController(
    platform: platform,
    client: http.Client.new,
    feed: Uri.parse(
      'http://127.0.0.1:${server.port}/releases/latest/download/update.json',
    ),
    now: () => now,
    startDelay: Duration.zero,
  );

  Future<UpdateController> started() async {
    final c = make();
    await c.start();
    return c;
  }

  test('finds, downloads, verifies and installs, in that order', () async {
    final c = await started();
    final found = c.state.value as UpdateAvailable;
    expect(found.update.version, '9.1.0');
    expect(found.update.notes.single.title, 'Better');
    expect(platform.installed, isEmpty);

    final seen = <int>[];
    c.state.addListener(() {
      final s = c.state.value;
      if (s is UpdateDownloading) seen.add(s.percent);
    });
    await c.download();
    expect(c.state.value, isA<UpdateReady>());
    expect(seen, isNotEmpty);
    expect(platform.installed, isEmpty, reason: 'only a tap installs');

    expect(await c.install(), isTrue);
    expect(platform.installed.single, endsWith('dhadda-9.1.0.apk'));
  });

  test('a release with a gzipped copy downloads that one', () async {
    packed = true;
    final c = await started();
    final found = (c.state.value as UpdateAvailable).update;
    expect(found.downloadSize, small.length);
    expect(found.size, body.length);
    final seen = <UpdateDownloading>[];
    c.state.addListener(() {
      if (c.state.value case final UpdateDownloading s) seen.add(s);
    });
    await c.download();
    expect(c.state.value, isA<UpdateReady>());
    expect(seen.every((s) => s.update.downloadSize == small.length), isTrue);
    expect(
      File('${platform.folder}/dhadda-9.1.0.apk').readAsBytesSync(),
      body,
    );
    // Still ready after the app was closed.
    expect((await started()).state.value, isA<UpdateReady>());
  });

  test('without its gzipped copy the plain APK comes, by its size', () async {
    packed = packedMissing = true;
    final c = await started();
    final seen = <UpdateDownloading>[];
    c.state.addListener(() {
      if (c.state.value case final UpdateDownloading s) seen.add(s);
    });
    await c.download();
    expect(c.state.value, isA<UpdateReady>());
    expect(seen.last.update.downloadSize, body.length);
    expect(seen.every((s) => s.percent <= 100), isTrue);
  });

  test('a gzipped download the app was closed on carries on', () async {
    packed = true;
    await started();
    File('${platform.folder}/dhadda-9.1.0.apk.gz.part')
      ..createSync(recursive: true)
      ..writeAsBytesSync(small.sublist(0, 100));
    final next = await started();
    while (next.state.value is! UpdateReady) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(Directory(platform.folder!).listSync(), hasLength(1));
  });

  test('asks GitHub every 15 minutes at most, across openings', () async {
    await started();
    expect(asked, 1);
    // Opened again soon after: the same update, without asking.
    now = now.add(const Duration(minutes: 14));
    final again = await started();
    expect(again.state.value, isA<UpdateAvailable>());
    expect(
      (again.state.value as UpdateFound).update.notes.single.title,
      'Better',
    );
    expect(asked, 1);
    now = now.add(const Duration(minutes: 1));
    await again.check();
    expect(asked, 2);
  });

  test('a tap asks at once, even switched off', () async {
    version = '1.0.0';
    final c = await started();
    expect(c.upToDate, isTrue);
    // Published a moment after the last look.
    version = '9.1.0';
    expect(await c.check(), UpdateCheck.skipped);
    expect(await c.check(asked: true), UpdateCheck.found);
    expect(c.state.value, isA<UpdateAvailable>());
    expect(c.upToDate, isFalse);
    await c.setChecksOn(false);
    expect(c.state.value, isA<UpdateNone>());
    expect(await c.check(asked: true), UpdateCheck.found);
    busy = true;
    expect(await c.check(asked: true), UpdateCheck.failed);
    expect(c.checking.value, isFalse);
  });

  test('two looks at once ask once', () async {
    final c = await started();
    final before = asked;
    await Future.wait([c.check(asked: true), c.check(asked: true)]);
    expect(asked, before + 1);
  });

  test('a check that was turned away is tried at the next opening', () async {
    busy = true;
    final c = await started();
    expect(c.state.value, isA<UpdateNone>());
    busy = false;
    now = now.add(const Duration(minutes: 1));
    await c.check();
    expect(c.state.value, isA<UpdateAvailable>());
    expect(asked, 2);
  });

  test('a clock set back does not stop checks', () async {
    await started();
    now = now.subtract(const Duration(days: 40));
    await (await started()).check();
    expect(asked, 2);
  });

  test('turned off, it never asks and forgets what it found', () async {
    final c = await started();
    await c.setChecksOn(false);
    expect(c.state.value, isA<UpdateNone>());
    now = now.add(const Duration(days: 3));
    await c.check();
    final next = await started();
    expect(next.state.value, isA<UpdateNone>());
    expect(asked, 1);
    await next.setChecksOn(true);
    await next.check();
    expect(await next.checksOn, isTrue);
  });

  test('a store copy never asks', () async {
    platform.folder = null;
    final c = await started();
    await c.check();
    expect(c.supported, isFalse);
    expect(asked, 0);
  });

  test('nothing newer leaves nothing', () async {
    version = '1.0.0';
    final c = await started();
    expect(c.state.value, isA<UpdateNone>());
    expect(await c.shouldOffer(), isFalse);
  });

  test('a wrong file is never offered for install', () async {
    wrongFile = true;
    final c = await started();
    await c.download();
    expect((c.state.value as UpdateFailed).problem, UpdateProblem.damaged);
    await c.install();
    expect(platform.installed, isEmpty);
    // Try again works from there.
    wrongFile = false;
    await c.download();
    expect(c.state.value, isA<UpdateReady>());
  });

  test('a file Android would refuse is removed', () async {
    platform.genuine = false;
    final c = await started();
    await c.download();
    expect((c.state.value as UpdateFailed).problem, UpdateProblem.refused);
    expect(Directory(platform.folder!).listSync(), isEmpty);
  });

  test('a finished download survives closing the app', () async {
    await (await started()).download();
    final next = await started();
    expect(next.state.value, isA<UpdateReady>());
  });

  test('a download the app was closed on carries on', () async {
    await started();
    File('${platform.folder}/dhadda-9.1.0.apk.part')
      ..createSync(recursive: true)
      ..writeAsBytesSync(body.sublist(0, 5000));
    final next = await started();
    while (next.state.value is! UpdateReady) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(File('${platform.folder}/dhadda-9.1.0.apk').existsSync(), isTrue);
  });

  test('old downloads are cleared', () async {
    await (await started()).download();
    version = '9.2.0';
    now = now.add(const Duration(days: 2));
    final next = await started();
    expect((next.state.value as UpdateAvailable).update.version, '9.2.0');
    expect(Directory(platform.folder!).listSync(), isEmpty);
  });

  test('Later puts the card away for a day, for that version', () async {
    final c = await started();
    expect(await c.shouldOffer(), isTrue);
    await c.later();
    expect(await c.shouldOffer(), isFalse);
    now = now.add(const Duration(hours: 23));
    expect(await c.shouldOffer(), isFalse);
    now = now.add(const Duration(hours: 1));
    expect(await c.shouldOffer(), isTrue);
    await c.later();
    version = '9.2.0';
    await c.check();
    expect(await c.shouldOffer(), isTrue);
  });

  test('an install that needed permission carries on once', () async {
    platform.allowed = false;
    final c = await started();
    await c.download();
    expect(await c.install(), isFalse);
    await c.askToInstall();
    expect(platform.opened, 1);
    // Came back without allowing it.
    expect(await c.resumeInstall(), isFalse);
    // Allowed; Android closed Dhadda meanwhile.
    platform.allowed = true;
    await started();
    expect(platform.installed, hasLength(1));
    expect(await (await started()).resumeInstall(), isFalse);
    expect(platform.installed, hasLength(1));
  });

  test('a permission given much later installs nothing by itself', () async {
    platform.allowed = false;
    final c = await started();
    await c.download();
    await c.askToInstall();
    platform.allowed = true;
    now = now.add(const Duration(minutes: 11));
    expect(await c.resumeInstall(), isFalse);
    expect(platform.installed, isEmpty);
  });
}
