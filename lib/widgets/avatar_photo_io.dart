import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Native implementation: the saved avatar path is a real local file.
ImageProvider avatarPhotoProvider(String path) => FileImage(File(path));

/// Writes the rendered 512x512 avatar PNG into app-private storage.
Future<String> saveAvatarPng(Uint8List bytes) async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File(
    '${dir.path}${Platform.pathSeparator}avatar_${DateTime.now().microsecondsSinceEpoch}.png',
  );
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
