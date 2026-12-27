import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

/// Why an update did not arrive.
enum UpdateProblem {
  /// No internet, or it dropped too many times.
  offline,

  /// The phone has no room for the file.
  space,

  /// The file is not the one GitHub described.
  damaged,

  /// Android says it is not a newer Dhadda signed with the same key.
  refused,
}

sealed class DownloadEvent {
  const DownloadEvent();
}

class DownloadProgress extends DownloadEvent {
  const DownloadProgress(this.received);
  final int received;
}

class DownloadDone extends DownloadEvent {
  const DownloadDone();
}

class DownloadStopped extends DownloadEvent {
  const DownloadStopped(this.problem);

  /// Null when it was cancelled.
  final UpdateProblem? problem;
}

typedef _Job = ({
  SendPort out,
  Uri url,
  String path,
  int size,
  String sha256,
  bool keptOnly,
  Duration retryStep,
});

/// One file downloaded and checked on its own isolate, so neither the network
/// nor the hashing ever takes time from the isolate that draws the app. The
/// file appears at [path] only once its size and SHA-256 are right; until then
/// it is `path.part`, which a later try continues.
class UpdateDownload {
  UpdateDownload._(this.events);

  /// Ends after [DownloadDone] or [DownloadStopped].
  final Stream<DownloadEvent> events;
  SendPort? _control;
  bool _cancelled = false;

  /// With [keptOnly], only checks a file downloaded earlier: a wrong one is
  /// removed and nothing is fetched.
  static UpdateDownload start({
    required Uri url,
    required String path,
    required int size,
    required String sha256,
    bool keptOnly = false,
    Duration retryStep = const Duration(seconds: 1),
  }) {
    final port = ReceivePort();
    final out = StreamController<DownloadEvent>();
    final download = UpdateDownload._(out.stream);
    void finish(DownloadEvent event) {
      if (out.isClosed) return;
      out.add(event);
      out.close();
      port.close();
    }

    port.listen((message) {
      switch (message) {
        case final SendPort control:
          download._control = control;
          if (download._cancelled) control.send(null);
        case final DownloadProgress progress:
          if (!out.isClosed) out.add(progress);
        case final DownloadEvent end:
          finish(end);
        // The isolate ended (null) or threw (a list) without a word.
        default:
          finish(const DownloadStopped(UpdateProblem.offline));
      }
    });
    final job = (
      out: port.sendPort,
      url: url,
      path: path,
      size: size,
      sha256: sha256,
      keptOnly: keptOnly,
      retryStep: retryStep,
    );
    Isolate.spawn(
      _run,
      job,
      onError: port.sendPort,
      onExit: port.sendPort,
      debugName: 'update-download',
    ).then<void>(
      (_) {},
      onError: (_) => finish(const DownloadStopped(UpdateProblem.offline)),
    );
    return download;
  }

  /// Stops and removes what arrived so far.
  void cancel() {
    _cancelled = true;
    _control?.send(null);
  }

  static const _tries = 5;

  static Future<void> _run(_Job job) async {
    final control = ReceivePort();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'Dhadda';
    var cancelled = false;
    final stop = Completer<void>();
    control.listen((_) {
      if (cancelled) return;
      cancelled = true;
      stop.complete();
      client.close(force: true);
    });
    job.out.send(control.sendPort);

    final part = File('${job.path}.part');
    final done = File(job.path);
    DownloadEvent end;
    try {
      await done.parent.create(recursive: true);
      if (await done.exists() && await _matches(done, job)) {
        end = const DownloadDone();
      } else if (job.keptOnly) {
        if (await done.exists()) await done.delete();
        end = const DownloadStopped(null);
      } else {
        end = await _fetch(job, client, part, () => cancelled, stop.future);
        if (end is DownloadDone) {
          if (!await _matches(part, job)) {
            end = const DownloadStopped(UpdateProblem.damaged);
          } else if (!cancelled) {
            await part.rename(done.path);
          }
        }
      }
    } on FileSystemException {
      end = const DownloadStopped(UpdateProblem.space);
    }
    if (cancelled) end = const DownloadStopped(null);
    // A damaged or cancelled file must not be continued later.
    if (end case DownloadStopped(problem: null || UpdateProblem.damaged)) {
      try {
        if (await part.exists()) await part.delete();
      } on FileSystemException {
        // The next try starts by checking it again.
      }
    }
    client.close(force: true);
    control.close();
    job.out.send(end);
  }

  static Future<bool> _matches(File file, _Job job) async {
    if (await file.length() != job.size) return false;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString() == job.sha256;
  }

  static Future<DownloadEvent> _fetch(
    _Job job,
    HttpClient client,
    File part,
    bool Function() cancelled,
    Future<void> stop,
  ) async {
    final clock = Stopwatch()..start();
    var told = -1;
    void tell(int received) {
      final percent = received * 100 ~/ job.size;
      // A few times a second at most, and only when the number changes.
      if (percent == told || (told >= 0 && clock.elapsedMilliseconds < 250)) {
        return;
      }
      told = percent;
      clock.reset();
      job.out.send(DownloadProgress(received));
    }

    var failures = 0;
    while (!cancelled()) {
      var have = await part.exists() ? await part.length() : 0;
      if (have > job.size) {
        await part.delete();
        have = 0;
      }
      if (have == job.size) return const DownloadDone();
      tell(have);
      final before = have;
      try {
        final request = await client.getUrl(job.url);
        if (have > 0) request.headers.set('range', 'bytes=$have-');
        final response = await request.close().timeout(
          const Duration(seconds: 30),
        );
        final resumed =
            response.statusCode == HttpStatus.partialContent &&
            '${response.headers.value('content-range')}'.startsWith(
              'bytes $have-',
            );
        if (!resumed && response.statusCode != HttpStatus.ok) {
          if (response.statusCode ==
              HttpStatus.requestedRangeNotSatisfiable) {
            await part.delete();
          }
          throw HttpException('${response.statusCode}');
        }
        // A server that ignores the range sends the whole file again.
        if (!resumed) have = 0;
        final file = await part.open(
          mode: resumed ? FileMode.append : FileMode.write,
        );
        try {
          await for (final chunk in response.timeout(
            const Duration(seconds: 30),
          )) {
            if (have + chunk.length > job.size) {
              return const DownloadStopped(UpdateProblem.damaged);
            }
            file.writeFromSync(chunk);
            have += chunk.length;
            tell(have);
          }
        } finally {
          file.closeSync();
        }
        if (have == job.size) return const DownloadDone();
      } on FileSystemException {
        rethrow;
      } on Exception {
        // Dropped, refused or stalled: wait and carry on from here.
      }
      if (have > before) failures = 0;
      if (++failures >= _tries) break;
      await Future.any([
        Future<void>.delayed(job.retryStep * (1 << (failures - 1))),
        stop,
      ]);
    }
    return const DownloadStopped(UpdateProblem.offline);
  }
}
