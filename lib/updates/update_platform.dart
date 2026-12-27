import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What Android knows about this copy of the app.
class UpdateSetup {
  const UpdateSetup({required this.abis, required this.folder});

  /// The phone's types, best first: "arm64-v8a", "armeabi-v7a".
  final List<String> abis;

  /// Where a download is kept (the app's own cache).
  final String folder;
}

/// The Android side of updating: `UpdateBridge.kt`.
class UpdatePlatform {
  const UpdatePlatform();

  static const channel = MethodChannel('expense/update');

  /// Null when this copy does not update itself: another system, a build made
  /// for an app store or F-Droid, or a copy a store installed.
  Future<UpdateSetup?> setup() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final info = await channel.invokeMapMethod<String, Object?>('setup');
      final folder = info?['folder'];
      if (folder is! String) return null;
      return UpdateSetup(
        abis: [for (final abi in (info?['abis'] as List?) ?? []) '$abi'],
        folder: folder,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Whether the file is a newer Dhadda signed with the same key.
  Future<bool> verify(String path) => _ask('verify', path);

  /// Whether Android lets Dhadda open its installer.
  Future<bool> canInstall() => _ask('canInstall');

  /// "Allow from this source" for Dhadda.
  Future<bool> openPermission() => _ask('openPermission');

  /// Hands the file to Android, which asks before it installs.
  Future<bool> install(String path) => _ask('install', path);

  Future<bool> _ask(String method, [String? path]) async {
    try {
      return await channel.invokeMethod<bool>(method, {'path': ?path}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
