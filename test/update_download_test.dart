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
}
