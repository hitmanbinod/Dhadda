import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_paths.dart';
import '../widgets/app_snack_bar.dart';
import 'file_sync.dart';

const _channel = MethodChannel('expense/backup');

/// Opens Android's Save screen for a backup, so the user picks the folder, and
/// says when it is saved. Where there is no such screen it is shared instead.
Future<void> saveBackup(BuildContext context, String text, String name) async {
  final messenger = ScaffoldMessenger.of(context);
  File? file;
  try {
    // The bytes go by file, not over the channel: photos make them large.
    final cache = await getTemporaryDirectory();
    file = File(p.join(cache.path, kBackupCacheFolder, name));
    await file.parent.create(recursive: true);
    await file.writeAsString(text, flush: true);
    final saved = await _channel.invokeMethod<bool>('save', {
      'path': file.path,
      'name': name,
      'mime': 'application/json',
    });
    if (saved == true) AppSnackBar.showOn(messenger, 'Backup saved.');
  } on MissingPluginException {
    if (context.mounted) await FileSync.exportJson(context, text, name);
  } on PlatformException catch (e) {
    if (e.code == 'NO_PICKER' && context.mounted) {
      await FileSync.exportJson(context, text, name);
    } else {
      AppSnackBar.showOn(
        messenger,
        'Could not save the backup there. Try another folder.',
      );
    }
  } on FileSystemException {
    AppSnackBar.showOn(messenger, 'Not enough space for the backup.');
  } finally {
    // Never leave a readable copy behind.
    try {
      await file?.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}
