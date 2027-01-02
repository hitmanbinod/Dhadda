import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../version.dart';
import '../whats_new.dart';
import 'app_update.dart';
import 'update_download.dart';
import 'update_platform.dart';

/// Where an update stands.
sealed class UpdateState {
  const UpdateState();
}

/// Nothing newer is known.
class UpdateNone extends UpdateState {
  const UpdateNone();
}

sealed class UpdateFound extends UpdateState {
  const UpdateFound(this.update);
  final AppUpdate update;
}

class UpdateAvailable extends UpdateFound {
  const UpdateAvailable(super.update);
}

class UpdateDownloading extends UpdateFound {
  const UpdateDownloading(super.update, this.received);
  final int received;

  /// 0 to 100.
  int get percent => (received * 100 ~/ update.downloadSize).clamp(0, 100);
}

class UpdateReady extends UpdateFound {
  const UpdateReady(super.update);
}

class UpdateFailed extends UpdateFound {
  const UpdateFailed(super.update, this.problem);
  final UpdateProblem problem;
}

/// How a look for a newer version ended.
enum UpdateCheck {
  /// Not asked: off, asked a moment ago, or a copy that a store updates.
  skipped,
  upToDate,
  found,

  /// GitHub did not answer.
  failed,
}

/// Asks GitHub for a newer version, downloads it when told to, and hands it to
/// Android. Nothing is downloaded or installed without a tap.
///
/// Only the widgets that show [state] listen to it, so a running download
/// never rebuilds a screen.
class UpdateController {
  UpdateController({
    this.platform = const UpdatePlatform(),
    http.Client Function()? client,
    DateTime Function()? now,
    Uri? feed,
    this.startDelay = const Duration(seconds: 2),
  }) : feed = feed ?? _defaultFeed,
       _client = client ?? http.Client.new,
       _now = now ?? DateTime.now;

  final UpdatePlatform platform;
  final http.Client Function() _client;
  final DateTime Function() _now;

  /// Keeps the first check out of the app's opening moments.
  final Duration startDelay;

  static const kCheck = 'update_check_v1';
  static const kCheckedAt = 'update_checked_at_v1';
  static const kFound = 'update_found_v1';
  static const kLater = 'update_later_v1';
  static const kInstallAsked = 'update_install_asked_v1';

  /// Long enough that going in and out of the app asks once, short enough that
  /// a new version is there at the next real opening.
  static const checkEvery = Duration(minutes: 15);
  static const laterFor = Duration(days: 1);

  /// How long a tap on Install outlives a visit to Android's settings, which
  /// may close Dhadda.
  static const installAskedFor = Duration(minutes: 10);

  /// The latest release's update.json; a test build can name another host with
  /// the same folders. A plain download on purpose: api.github.com answers only
  /// 60 questions an hour per internet address, and many phones share one.
  final Uri feed;
  static final Uri _defaultFeed = Uri.parse(
    const String.fromEnvironment(
      'DHADDA_UPDATE_FEED',
      defaultValue:
          'https://github.com/hitmanbinod/Dhadda/releases/latest/download/'
          'update.json',
    ),
  );

  final ValueNotifier<UpdateState> _state = ValueNotifier(const UpdateNone());
  ValueListenable<UpdateState> get state => _state;

  @visibleForTesting
  set debugState(UpdateState value) => _state.value = value;

  UpdateSetup? _setup;
  Future<UpdateSetup?>? _setupAsked;
  UpdateDownload? _download;
  Future<UpdateCheck>? _running;

  final ValueNotifier<bool> _checking = ValueNotifier(false);

  /// True while GitHub is being asked.
  ValueListenable<bool> get checking => _checking;

  /// When GitHub last answered; null before that, or once it is forgotten.
  DateTime? get checkedAt => _checkedAt;
  DateTime? _checkedAt;

  /// Whether the last answer is fresh enough to say "Up to date".
  bool get upToDate {
    final at = _checkedAt;
    if (at == null || _state.value is! UpdateNone) return false;
    final ago = _now().difference(at);
    return !ago.isNegative && ago < const Duration(days: 1);
  }

  /// True when this copy updates itself; known after [start].
  bool get supported => _setup != null;

  /// Whether this copy updates itself, asking Android the first time.
  Future<bool> ensureSupported() async {
    _setup = await (_setupAsked ??= platform.setup());
    return supported;
  }

  Future<bool> get checksOn async =>
      (await SharedPreferences.getInstance()).getBool(kCheck) ?? true;

  /// Off also takes away what the last check found, unless it is already
  /// being downloaded.
  Future<void> setChecksOn(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kCheck, on);
    if (on) {
      unawaited(check());
      return;
    }
    await prefs.remove(kFound);
    await prefs.remove(kCheckedAt);
    _checkedAt = null;
    if (_state.value is UpdateAvailable) _state.value = const UpdateNone();
  }

  bool _started = false;

  /// Once per launch: brings back what the last check found, then checks.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    if (!await ensureSupported()) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getInt(kCheckedAt) case final int at) {
      _checkedAt = DateTime.fromMillisecondsSinceEpoch(at);
    }
    final kept = AppUpdate.decode(prefs.getString(kFound) ?? '');
    if (kept != null && versionIsBefore(currentAppVersion, kept.version)) {
      await _found(kept);
    } else {
      await prefs.remove(kFound);
      await _clearFolder();
    }
    if (await resumeInstall()) return;
    await Future<void>.delayed(startDelay);
    await check();
  }

  /// Asks GitHub, at most every [checkEvery] and only while checks are on.
  /// [asked] is a tap on "Check for updates": it always asks. A look that is
  /// already under way answers both.
  Future<UpdateCheck> check({bool asked = false}) async {
    if (!supported) return UpdateCheck.skipped;
    if (_running case final running?) return running;
    if (_state.value is UpdateDownloading) return UpdateCheck.found;
    if (!asked) {
      if (!await checksOn) return UpdateCheck.skipped;
      final prefs = await SharedPreferences.getInstance();
      final now = _now();
      final last = DateTime.fromMillisecondsSinceEpoch(
        prefs.getInt(kCheckedAt) ?? 0,
      );
      // A clock set back must not stop checks until it catches up.
      if (!last.isAfter(now) && now.difference(last) < checkEvery) {
        return UpdateCheck.skipped;
      }
      if (_running case final running?) return running;
    }
    _checking.value = true;
    return _running = _ask(asked).whenComplete(() {
      _running = null;
      _checking.value = false;
    });
  }

  Future<UpdateCheck> _ask(bool asked) async {
    final prefs = await SharedPreferences.getInstance();
    final now = _now();
    final client = _client();
    try {
      final update = readRelease(
        await _getJson(client, feed),
        feed: feed,
        current: currentAppVersion,
        abis: _setup!.abis,
      );
      await prefs.setInt(kCheckedAt, now.millisecondsSinceEpoch);
      _checkedAt = now;
      if (update == null) return UpdateCheck.upToDate;
      if (_state.value is UpdateDownloading) return UpdateCheck.found;
      // Turned off while GitHub was answering.
      if (!asked && !await checksOn) return UpdateCheck.skipped;
      await prefs.setString(kFound, update.encode());
      await _found(update);
      return UpdateCheck.found;
    } catch (_) {
      // Offline or GitHub is busy: the next opening tries again.
      return UpdateCheck.failed;
    } finally {
      client.close();
    }
  }

  Future<Object?> _getJson(http.Client client, Uri url) async {
    final response = await client
        .get(url, headers: const {'user-agent': 'Dhadda'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200 || response.bodyBytes.length > 1 << 20) {
      throw const FormatException();
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// Shows [update]; one that is already here in full goes straight to ready,
  /// and one the app was closed on carries on.
  Future<void> _found(AppUpdate update) async {
    final now = _state.value;
    if (now is UpdateReady && now.update.version == update.version) return;
    _state.value = UpdateAvailable(update);
    final file = File(_path(update));
    await _clearFolder(keep: file.path);
    if (await file.exists()) {
      await _fetch(update, keptOnly: true);
    } else if (await File('${file.path}.part').exists() ||
        await File('${file.path}.gz.part').exists()) {
      // Asked for before the app was closed; cancelling removes this file.
      unawaited(_fetch(update));
    }
  }

  String _path(AppUpdate update) =>
      '${_setup!.folder}/dhadda-${update.version}.apk';

  /// Old downloads go; [keep] and its unfinished part stay.
  Future<void> _clearFolder({String? keep}) async {
    try {
      final folder = Directory(_setup!.folder);
      if (!await folder.exists()) return;
      await for (final entry in folder.list()) {
        if (keep != null &&
            entry.uri.pathSegments.last.startsWith(
              Uri.file(keep).pathSegments.last,
            )) {
          continue;
        }
        await entry.delete(recursive: true);
      }
    } on FileSystemException {
      // The cache is Android's to clear too.
    }
  }

  /// Downloads the update that was found. Leaving the app or the card does
  /// not stop it; a dropped one carries on where it stopped.
  Future<void> download() async {
    final now = _state.value;
    if (now is UpdateAvailable || now is UpdateFailed) {
      // Chosen already: the ring shows the rest, the card stays away.
      await later();
      await _fetch((now as UpdateFound).update);
    }
  }

  Future<void> _fetch(AppUpdate update, {bool keptOnly = false}) async {
    if (_download != null) return;
    if (!keptOnly) _state.value = UpdateDownloading(update, 0);
    final path = _path(update);
    final download = _download = UpdateDownload.start(
      url: update.url,
      path: path,
      size: update.size,
      sha256: update.sha256,
      packed: update.packed,
      keptOnly: keptOnly,
    );
    var coming = update;
    await for (final event in download.events) {
      switch (event) {
        case DownloadProgress(:final received):
          _state.value = UpdateDownloading(coming, received);
        case DownloadPlain():
          coming = update.plain;
          _state.value = UpdateDownloading(coming, 0);
        case DownloadDone():
          if (await platform.verify(path)) {
            _state.value = UpdateReady(update);
          } else {
            await _clearFolder();
            _state.value = UpdateFailed(update, UpdateProblem.refused);
          }
        case DownloadStopped(problem: null):
          _state.value = UpdateAvailable(update);
        case DownloadStopped(:final problem?):
          _state.value = UpdateFailed(update, problem);
      }
    }
    _download = null;
  }

  void cancel() => _download?.cancel();

  /// Whether to bring the card up unasked: something to download or install
  /// that was not put off in the last day.
  Future<bool> shouldOffer() async {
    final now = _state.value;
    if (now is! UpdateAvailable && now is! UpdateReady) return false;
    final prefs = await SharedPreferences.getInstance();
    final later = (prefs.getString(kLater) ?? '').split(' ');
    if (later.length != 2) return true;
    if (later.first != (now as UpdateFound).update.version) return true;
    final since = DateTime.fromMillisecondsSinceEpoch(
      int.tryParse(later.last) ?? 0,
    );
    return since.isAfter(_now()) || _now().difference(since) >= laterFor;
  }

  /// Puts the card away for a day; the dot in Settings stays.
  Future<void> later() async {
    final now = _state.value;
    if (now is! UpdateFound) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      kLater,
      '${now.update.version} ${_now().millisecondsSinceEpoch}',
    );
  }

  /// Opens Android's installer. False when Android wants "Allow from this
  /// source" first.
  Future<bool> install() async {
    final now = _state.value;
    if (now is! UpdateReady) return true;
    if (!await platform.canInstall()) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kInstallAsked);
    await later();
    if (!await platform.install(_path(now.update))) {
      _state.value = UpdateFailed(now.update, UpdateProblem.refused);
    }
    return true;
  }

  /// Opens "Allow from this source" and remembers that Install was tapped.
  Future<void> askToInstall() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(kInstallAsked, _now().millisecondsSinceEpoch);
    await platform.openPermission();
  }

  /// Back from Android's settings, or opened again because the settings closed
  /// Dhadda: carries on with the install that was tapped. True when it did.
  Future<bool> resumeInstall() async {
    if (_state.value is! UpdateReady) return false;
    final prefs = await SharedPreferences.getInstance();
    final asked = prefs.getInt(kInstallAsked);
    if (asked == null) return false;
    final since = _now().difference(DateTime.fromMillisecondsSinceEpoch(asked));
    if (since.isNegative || since > installAskedFor) {
      await prefs.remove(kInstallAsked);
      return false;
    }
    if (!await platform.canInstall()) return false;
    return install();
  }
}

/// The one updater; tests put their own here.
UpdateController appUpdates = UpdateController();
