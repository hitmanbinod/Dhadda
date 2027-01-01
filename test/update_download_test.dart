import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:expense/updates/update_download.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real download, on its own isolate, against a server on this computer.
void main() {
  late Directory dir;
  late HttpServer server;
  late String path;
  final body = Uint8List.fromList([
    for (var i = 0; i < 300000; i++) (i * 7 + i ~/ 251) % 256,
  ]);
  final hash = sha256.convert(body).toString();
  late FutureOr<void> Function(HttpRequest, int from) answer;
  final asked = <String?>[];

  Future<void> send(HttpRequest r, int from, {int? stopAt}) async {
    r.response.statusCode = from > 0 ? 206 : 200;
    if (from > 0) {
      r.response.headers.set(
        'content-range',
        'bytes $from-${body.length - 1}/${body.length}',
      );
    }
    r.response.contentLength = body.length - from;
    if (stopAt == null) {
      r.response.add(body.sublist(from));
      await r.response.close();
      return;
    }
    // A line that drops: part of the body, then the socket is gone.
    final socket = await r.response.detachSocket();
    socket.add(body.sublist(from, stopAt));
    await socket.flush();
    socket.destroy();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dhadda_update');
    path = '${dir.path}/update/dhadda-2.0.0.apk';
    asked.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      final range = r.headers.value('range');
      asked.add(range);
      final from = int.parse(
        RegExp(r'bytes=(\d+)-').firstMatch(range ?? '')?.group(1) ?? '0',
      );
      try {
        await answer(r, from);
      } catch (_) {
        // The phone hung up.
      }
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  UpdateDownload start({int? size, String? sha, bool keptOnly = false}) =>
      UpdateDownload.start(
        url: Uri.parse('http://127.0.0.1:${server.port}/x.apk'),
        path: path,
        size: size ?? body.length,
        sha256: sha ?? hash,
        keptOnly: keptOnly,
        retryStep: const Duration(milliseconds: 10),
      );

  bool exists(String p) => File(p).existsSync();

  test('arrives whole, checked, under its own name', () async {
    answer = send;
    final events = await start().events.toList();
    expect(events.last, isA<DownloadDone>());
    expect(events.first, isA<DownloadProgress>());
    expect(File(path).readAsBytesSync(), body);
    expect(exists('$path.part'), isFalse);
  });

  test('a dropped line carries on where it stopped', () async {
    answer = (r, from) => send(r, from, stopAt: from == 0 ? 120000 : null);
    final events = await start().events.toList();
    expect(events.last, isA<DownloadDone>());
    expect(File(path).readAsBytesSync(), body);
    expect(asked, [null, 'bytes=120000-']);
  });

  test('a server that ignores the range starts again', () async {
    answer = (r, from) =>
        asked.length == 1 ? send(r, 0, stopAt: 90000) : send(r, 0);
    final events = await start().events.toList();
    expect(events.last, isA<DownloadDone>());
    expect(File(path).readAsBytesSync(), body);
  });

  test('a wrong file is thrown away', () async {
    answer = send;
    final events = await start(sha: 'b' * 64).events.toList();
    expect((events.last as DownloadStopped).problem, UpdateProblem.damaged);
    expect(exists(path), isFalse);
    expect(exists('$path.part'), isFalse);
  });

  test('more bytes than promised are never kept', () async {
    answer = send;
    final events = await start(size: 1000).events.toList();
    expect((events.last as DownloadStopped).problem, UpdateProblem.damaged);
    expect(exists(path), isFalse);
    expect(exists('$path.part'), isFalse);
  });

  test('gives up after five failures and keeps what arrived', () async {
    answer = (r, from) {
      if (from == 0) return send(r, 0, stopAt: 50000);
      r.response.statusCode = 503;
      return r.response.close();
    };
    final events = await start().events.toList();
    expect((events.last as DownloadStopped).problem, UpdateProblem.offline);
    expect(asked, hasLength(5));
    expect(File('$path.part').lengthSync(), 50000);

    // Try again: only the rest is asked for.
    asked.clear();
    answer = send;
    expect((await start().events.toList()).last, isA<DownloadDone>());
    expect(asked, ['bytes=50000-']);
  });

  test('cancel stops at once and leaves nothing', () async {
    final hold = Completer<void>();
    answer = (r, from) async {
      r.response.contentLength = body.length;
      r.response.add(body.sublist(0, 60000));
      await r.response.flush();
      await hold.future;
    };
    final download = start();
    final events = <DownloadEvent>[];
    await for (final event in download.events) {
      events.add(event);
      if (event is DownloadProgress) download.cancel();
    }
    hold.complete();
    expect((events.last as DownloadStopped).problem, isNull);
    expect(exists(path), isFalse);
    expect(exists('$path.part'), isFalse);
  });

  test('a file from an earlier opening is checked, not fetched', () async {
    answer = send;
    await start().events.drain<void>();
    asked.clear();
    expect(
      (await start(keptOnly: true).events.toList()).single,
      isA<DownloadDone>(),
    );
    File(path).writeAsBytesSync([1, 2, 3]);
    final events = await start(keptOnly: true).events.toList();
    expect((events.single as DownloadStopped).problem, isNull);
    expect(exists(path), isFalse);
    expect(asked, isEmpty);
  });

  group('the gzipped copy', () {
    // Repeats, so that it packs well, like an APK's code.
    final apk = Uint8List.fromList([
      for (var i = 0; i < 400000; i++) (i % 977) * (i ~/ 40000 + 1) % 251,
    ]);
    final apkHash = '${sha256.convert(apk)}';
    final small = Uint8List.fromList(gzip.encode(apk));
    late Map<String, Uint8List?> files;
    late List<String> got;
    int? dropSmallAt;

    setUp(() {
      files = {'/x.apk': apk, '/x.apk.gz': small};
      got = [];
      dropSmallAt = null;
      answer = (r, from) async {
        final name = r.uri.path;
        got.add(from > 0 ? '$name from $from' : name);
        final file = files[name];
        if (file == null) {
          r.response.statusCode = 404;
          return r.response.close();
        }
        r.response.statusCode = from > 0 ? 206 : 200;
        if (from > 0) {
          r.response.headers.set(
            'content-range',
            'bytes $from-${file.length - 1}/${file.length}',
          );
        }
        r.response.contentLength = file.length - from;
        final stop = name.endsWith('.gz') && from == 0 ? dropSmallAt : null;
        if (stop == null) {
          r.response.add(file.sublist(from));
          return r.response.close();
        }
        final socket = await r.response.detachSocket();
        socket.add(file.sublist(from, stop));
        await socket.flush();
        socket.destroy();
      };
    });

    UpdateDownload fetch({Uint8List? packed, bool keptOnly = false}) {
      final gz = packed ?? small;
      return UpdateDownload.start(
        url: Uri.parse('http://127.0.0.1:${server.port}/x.apk'),
        path: path,
        size: apk.length,
        sha256: apkHash,
        packed: (
          url: Uri.parse('http://127.0.0.1:${server.port}/x.apk.gz'),
          size: gz.length,
          sha256: '${sha256.convert(gz)}',
        ),
        keptOnly: keptOnly,
        retryStep: const Duration(milliseconds: 10),
      );
    }

    /// Only the whole, right APK is left in the folder.
    void expectApkAlone() {
      expect(File(path).readAsBytesSync(), apk);
      expect(File(path).parent.listSync(), hasLength(1));
    }

    test('is all that is fetched, and becomes the same APK', () async {
      final events = await fetch().events.toList();
      expect(events.last, isA<DownloadDone>());
      expect(events.whereType<DownloadPlain>(), isEmpty);
      expect(got, ['/x.apk.gz']);
      expect(small.length, lessThan(apk.length ~/ 2));
      for (final e in events.whereType<DownloadProgress>()) {
        expect(e.received, lessThanOrEqualTo(small.length));
      }
      expectApkAlone();
    });

    test('carries on after a dropped line', () async {
      dropSmallAt = 900;
      expect((await fetch().events.toList()).last, isA<DownloadDone>());
      expect(got, ['/x.apk.gz', '/x.apk.gz from 900']);
      expectApkAlone();
    });

    test('not there: the plain APK comes at once', () async {
      files['/x.apk.gz'] = null;
      final events = await fetch().events.toList();
      expect(events.last, isA<DownloadDone>());
      expect(events.whereType<DownloadPlain>(), hasLength(1));
      expect(got, ['/x.apk.gz', '/x.apk']);
      expectApkAlone();
    });

    test('damaged on the way: the plain APK comes', () async {
      files['/x.apk.gz'] = Uint8List.fromList(small)..[700] ^= 1;
      expect((await fetch().events.toList()).last, isA<DownloadDone>());
      expect(got, ['/x.apk.gz', '/x.apk']);
      expectApkAlone();
    });

    test('longer than promised: the plain APK comes', () async {
      files['/x.apk.gz'] = Uint8List(small.length + 500);
      expect((await fetch().events.toList()).last, isA<DownloadDone>());
      expect(got.last, '/x.apk');
      expectApkAlone();
    });

    final wrong = <String, Uint8List>{
      'not gzip at all': Uint8List.fromList(List.filled(5000, 7)),
      'another file inside': Uint8List.fromList(
        gzip.encode(Uint8List(apk.length)),
      ),
      'a file inside that is too long': Uint8List.fromList(
        gzip.encode(Uint8List(apk.length * 40)),
      ),
      'cut short': small.sublist(0, small.length - 400),
    };
    for (final MapEntry(key: what, value: bytes) in wrong.entries) {
      test('$what: the plain APK comes', () async {
        files['/x.apk.gz'] = bytes;
        final events = await fetch(packed: bytes).events.toList();
        expect(events.last, isA<DownloadDone>());
        expect(events.whereType<DownloadPlain>(), hasLength(1));
        expect(got, ['/x.apk.gz', '/x.apk']);
        expectApkAlone();
      });
    }

    test('both wrong: nothing is kept', () async {
      files['/x.apk.gz'] = Uint8List(small.length);
      files['/x.apk'] = Uint8List(apk.length);
      final events = await fetch().events.toList();
      expect((events.last as DownloadStopped).problem, UpdateProblem.damaged);
      expect(Directory(File(path).parent.path).listSync(), isEmpty);
    });

    test('offline keeps what came, and a later try asks for the rest', () async {
      final serve = answer;
      answer = (r, from) {
        if (from == 0) return serve(r, from);
        r.response.statusCode = 503;
        return r.response.close();
      };
      dropSmallAt = 1000;
      final events = await fetch().events.toList();
      expect((events.last as DownloadStopped).problem, UpdateProblem.offline);
      expect(events.whereType<DownloadPlain>(), isEmpty);
      expect(File('$path.gz.part').lengthSync(), 1000);

      answer = serve;
      got.clear();
      expect((await fetch().events.toList()).last, isA<DownloadDone>());
      expect(got, ['/x.apk.gz from 1000']);
      expectApkAlone();
    });

    test('a plain download that was under way carries on as it is', () async {
      File('$path.part')
        ..createSync(recursive: true)
        ..writeAsBytesSync(apk.sublist(0, 250000));
      final events = await fetch().events.toList();
      expect(events.first, isA<DownloadPlain>());
      expect(events.last, isA<DownloadDone>());
      expect(got, ['/x.apk from 250000']);
      expectApkAlone();
    });

    test('what a closed app left half unpacked does no harm', () async {
      File('$path.unpacked')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(900000, 3));
      expect((await fetch().events.toList()).last, isA<DownloadDone>());
      expectApkAlone();
    });

    test('cancel leaves nothing', () async {
      final hold = Completer<void>();
      answer = (r, from) async {
        r.response.contentLength = small.length;
        r.response.add(small.sublist(0, small.length ~/ 2));
        await r.response.flush();
        await hold.future;
      };
      final download = fetch();
      DownloadEvent? last;
      await for (final event in download.events) {
        last = event;
        if (event is DownloadProgress) download.cancel();
      }
      hold.complete();
      expect((last! as DownloadStopped).problem, isNull);
      expect(Directory(File(path).parent.path).listSync(), isEmpty);
    });

    test('a finished APK is checked, not fetched', () async {
      await fetch().events.drain<void>();
      got.clear();
      expect(
        (await fetch(keptOnly: true).events.toList()).single,
        isA<DownloadDone>(),
      );
      expect(got, isEmpty);
    });
  });
}
