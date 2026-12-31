import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Web fallback: no local-file access, so show the bundled app icon instead
/// of attempting to read a native path.
ImageProvider avatarPhotoProvider(String path) =>
    const AssetImage('assets/icon/app_icon.png');

bool avatarPhotoExists(String path) => path.isNotEmpty;

/// Web has no app-private file storage; photo editing is phone-only.
Future<String> saveAvatarPng(Uint8List bytes) async => '';
