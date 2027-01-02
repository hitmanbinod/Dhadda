import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_paths.dart';
import '../widgets/app_snack_bar.dart';
import 'file_sync.dart';

const _channel = MethodChannel('expense/backup');

/// How a save on Android's own Save screen ended.
enum DeviceSave {
  saved,

  /// The user went back without choosing a place.
  cancelled,

  /// This device has no such screen.
  noScreen,
  failed,
  noSpace,
}

/// Opens Android's Save screen for a file, so the user picks the folder. The
/// app needs no storage permission and can write only to what was picked.
Future<DeviceSave> saveOnDevice({
  required Future<void> Function(File file) write,
  required String name,
  required String mime,
}) async {
  File? file;
  try {
    // The bytes go by file, not over the channel: photos make them large.
    final cache = await getTemporaryDirectory();
    file = File(p.join(cache.path, kBackupCacheFolder, name));
    await file.parent.create(recursive: true);
    await write(file);
    final saved = await _channel.invokeMethod<bool>('save', {
      'path': file.path,
      'name': name,
      'mime': mime,
    });
    return saved == true ? DeviceSave.saved : DeviceSave.cancelled;
  } on MissingPluginException {
    return DeviceSave.noScreen;
  } on PlatformException catch (e) {
    return e.code == 'NO_PICKER' ? DeviceSave.noScreen : DeviceSave.failed;
  } on FileSystemException {
    return DeviceSave.noSpace;
  } finally {
    // Never leave a readable copy behind.
    try {
      await file?.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// [saveOnDevice] for a picture or a PDF.
Future<DeviceSave> saveBytesOnDevice(
  Uint8List bytes, {
  required String name,
  required String mime,
}) => saveOnDevice(
  write: (file) => file.writeAsBytes(bytes, flush: true),
  name: name,
  mime: mime,
);

/// Saves a backup where the user says, and says when it is saved. Where there
/// is no Save screen it is shared instead.
Future<void> saveBackup(BuildContext context, String text, String name) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await saveOnDevice(
    write: (file) => file.writeAsString(text, flush: true),
    name: name,
    mime: 'application/json',
  );
  switch (result) {
    case DeviceSave.saved:
      AppSnackBar.showOn(messenger, 'Backup saved.');
    case DeviceSave.cancelled:
      break;
    case DeviceSave.noScreen:
      if (context.mounted) await FileSync.exportJson(context, text, name);
    case DeviceSave.failed:
      AppSnackBar.showOn(
        messenger,
        'Could not save the backup there. Try another folder.',
      );
    case DeviceSave.noSpace:
      AppSnackBar.showOn(messenger, 'Not enough space for the backup.');
  }
}
