import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_paths.dart';
import '../store.dart';
import 'backup_crypto.dart';
import 'backup_receipts.dart';

/// Why the last save did not work, as its row in Settings says it.
enum AutoBackupProblem {
  gone('Folder not found. Choose it again.'),
  full('No space left there. Free some up or choose another folder.'),
  receipts('Could not add the receipts. Switch off Include receipts.'),
  failed('Could not save there. Choose another folder.');

  const AutoBackupProblem(this.text);
  final String text;
}

/// Settings > Backup > Auto backup. Saves the same file as Export backup to a
/// folder the user chose, each time the app is left and something changed: one
/// file a day, the newest [keepDays]. A choice of this phone, so it is in no
/// backup and never synced. The files and the folder itself are Android's side
/// (`BackupFolder.kt`), which only deletes files it made.
class AutoBackup extends ChangeNotifier {
  static const keepDays = 7;
  static const _key = 'auto_backup_v1';
  static const _channel = MethodChannel('expense/backup');

  bool on = false;

  /// The chosen folder's name; empty until there is one.
  String folder = '';
  DateTime? last;
  AutoBackupProblem? problem;
  bool saving = false;

  /// Encrypts each file while there is one. Kept on this phone beside the
  /// entries themselves, which it could not protect any better.
  BackupKey? _seal;
  bool get encrypted => _seal != null;

  /// What the last saved file held, to skip a save when nothing changed.
  String _saved = '';
  bool _again = false;

  /// Moves on whenever the folder does, so a save that is still running does
  /// not report on the new one.
  int _run = 0;

  late final Future<void> _ready = _load();

  Future<void> _load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      on = map['on'] == true;
      folder = '${map['folder'] ?? ''}';
      last = DateTime.tryParse('${map['last'] ?? ''}');
      problem = AutoBackupProblem.values.asNameMap()[map['problem']];
      _saved = '${map['saved'] ?? ''}';
      if (map case {'salt': final String salt, 'key': final String key}) {
        _seal = (salt: salt, key: key);
      }
      notifyListeners();
    } catch (_) {
      // Unreadable: off, as on a new install.
    }
  }

  Future<void> _store() async {
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode({
        'on': on,
        'folder': folder,
        'last': last?.toIso8601String(),
        'problem': problem?.name,
        'saved': _saved,
        'salt': ?_seal?.salt,
        'key': ?_seal?.key,
      }),
    );
  }

  /// Opens Android's folder screen; a chosen folder switches auto backup on
  /// and gets its first file at once. Throws when the folder cannot be used.
  Future<void> chooseFolder(ExpenseStore store) async {
    await _ready;
    final name = await _channel.invokeMethod<String>('pickFolder');
    if (name == null) return;
    _run++;
    on = true;
    folder = name.isEmpty ? 'Chosen' : name;
    last = null;
    problem = null;
    _saved = '';
    await _store();
    await save(store);
  }

  /// Back on, in the folder chosen before.
  Future<void> turnOn(ExpenseStore store) async {
    await _ready;
    on = true;
    await _store();
    await save(store);
  }

  Future<void> turnOff() async {
    await _ready;
    on = false;
    await _store();
  }

  /// From now on the files open only with [password]. Today's is written again
  /// at once; the older ones stay as they are until newer ones replace them.
  Future<void> encrypt(ExpenseStore store, String password) async {
    await _ready;
    final seal = await compute(BackupCrypto.newKey, password);
    await _sealWith(seal);
    await save(store);
  }

  /// The next file has no password.
  Future<void> stopEncrypting() async {
    await _ready;
    await _sealWith(null);
  }

  Future<void> _sealWith(BackupKey? seal) async {
    _run++;
    _seal = seal;
    _saved = '';
    await _store();
  }

  /// "Erase all data": off, and no more access to the folder. The files stay.
  Future<void> forget() async {
    await _ready;
    if (folder.isEmpty) return;
    _run++;
    on = false;
    folder = '';
    last = null;
    problem = null;
    _saved = '';
    _seal = null;
    notifyListeners();
    try {
      await _channel.invokeMethod<void>('forgetFolder');
    } on MissingPluginException {
      // Not on Android: there is no folder.
    } on PlatformException {
      // Nothing left to let go of.
    }
  }

  /// Looks whether the folder and the last file are still there, for Settings.
  Future<void> check() async {
    await _ready;
    if (!on || saving) return;
    final run = _run;
    String? found;
    try {
      found = await _channel.invokeMethod<String>('checkFolder');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (run != _run || saving) return;
    if (found == 'gone') {
      if (problem == AutoBackupProblem.gone) return;
      problem = AutoBackupProblem.gone;
    } else if (problem == AutoBackupProblem.gone) {
      problem = null;
    } else if (found != 'empty' || _saved.isEmpty) {
      return;
    }
    // The last file is not there: the next save makes one again.
    if (found != 'ok') _saved = '';
    await _store();
  }

  /// Saves if it is on and something changed. Never throws.
  Future<void> save(ExpenseStore store) async {
    await _ready;
    if (saving) {
      _again = true;
      return;
    }
    saving = true;
    // "Saving…" in Settings, until there is a last backup to name.
    if (on && last == null) notifyListeners();
    try {
      do {
        _again = false;
        await _saveOnce(store);
      } while (_again);
    } catch (e) {
      debugPrint('Dhadda: auto backup: ${e.runtimeType}');
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  Future<void> _saveOnce(ExpenseStore store) async {
    // Without its database the app looks empty: that must not be saved.
    if (!on || !store.loaded || store.databaseProblem.isNotEmpty) return;
    final run = _run;
    final seal = _seal;
    AutoBackupProblem? wrong;
    var saved = _saved;
    File? file;
    try {
      final json = store.exportJson();
      final pictures = await backupPicturesOf(store);
      saved = await compute(_fingerprint, (json: json, files: pictures));
      if (saved == _saved) {
        if (problem == null) return;
      } else {
        final cache = await getTemporaryDirectory();
        file = File(p.join(cache.path, kBackupCacheFolder, 'auto.json'));
        await file.parent.create(recursive: true);
        try {
          await writeBackupFile(file.path, json, pictures, key: seal);
        } on FileSystemException catch (e) {
          throw e.path == file.path ? e : const _Receipts();
        } on FormatException {
          // More photos than an encrypted file may hold.
          throw const _Receipts();
        }
        if (run != _run || !on) return;
        final now = DateTime.now().toIso8601String();
        final day = now.substring(0, 10);
        await _channel.invokeMethod<void>('autoSave', {
          'path': file.path,
          'name':
              'dhadda-auto-$day-${now.substring(11, 19).replaceAll(':', '')}'
              '${seal == null ? '' : '.enc'}.json',
          'day': day,
          'keep': keepDays,
        });
      }
    } on _Receipts {
      wrong = AutoBackupProblem.receipts;
    } on PlatformException catch (e) {
      wrong = switch (e.code) {
        'GONE' => AutoBackupProblem.gone,
        'FULL' => AutoBackupProblem.full,
        _ => AutoBackupProblem.failed,
      };
    } on FileSystemException catch (e) {
      wrong = e.osError?.errorCode == 28
          ? AutoBackupProblem.full
          : AutoBackupProblem.failed;
    } finally {
      // Never leave a readable copy behind.
      try {
        await file?.delete();
      } on FileSystemException {
        // Already gone.
      }
    }
    if (run != _run) return;
    problem = wrong;
    if (wrong == null && file != null) {
      _saved = saved;
      last = DateTime.now();
    }
    await _store();
  }
}

class _Receipts implements Exception {
  const _Receipts();
}

/// Pictures never change once stored, so their names stand for them. Those of
/// QR cards and the profile are in the JSON already.
String _fingerprint(({String json, BackupPictures files}) input) {
  final names = [
    for (final f in input.files.receipts) '${f.entryId}/${f.name}',
  ]..sort();
  return '${sha256.convert(utf8.encode('${input.json}\n${names.join('\n')}'))}';
}

/// Replaced in tests.
AutoBackup autoBackup = AutoBackup();
