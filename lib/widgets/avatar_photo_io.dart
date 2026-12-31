import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_paths.dart';

/// Native implementation: the saved avatar path is a real local file.
ImageProvider avatarPhotoProvider(String path) => FileImage(File(path));

/// The picked file lives in the picker's cache, which Android may clear.
bool avatarPhotoExists(String path) =>
    path.isNotEmpty && File(path).existsSync();

/// Writes the rendered 512x512 avatar PNG into app-private storage.
Future<String> saveAvatarPng(Uint8List bytes) async {
  final dir = await appDocumentsDir();
  final file = File(
    '${dir.path}${Platform.pathSeparator}avatar_${DateTime.now().microsecondsSinceEpoch}.png',
  );
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
