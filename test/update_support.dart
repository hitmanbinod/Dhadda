import 'package:expense/updates/app_update.dart';
import 'package:expense/updates/update_controller.dart';
import 'package:expense/updates/update_platform.dart';
import 'package:expense/whats_new.dart';

/// Android's side of updating, answered by the test.
class FakePlatform extends UpdatePlatform {
  FakePlatform({this.folder});

  String? folder;
  bool genuine = true;
  bool allowed = true;
  int opened = 0;
  final installed = <String>[];

  @override
  Future<UpdateSetup?> setup() async => folder == null
      ? null
      : UpdateSetup(abis: const ['arm64-v8a'], folder: folder!);
  @override
  Future<bool> verify(String path) async => genuine;
  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<bool> openPermission() async => ++opened > 0;
  @override
  Future<bool> install(String path) async {
    installed.add(path);
    return true;
  }
}

final testUpdate = AppUpdate(
  version: '9.1.0',
  url: Uri.parse('https://example.test/x.apk'),
  size: 31000000,
  sha256: 'a' * 64,
  notes: whatsNewFor('1.13.0')!,
  hero: kWhatsNewHeroes['1.13.0'],
);

/// Puts a controller with [platform] in the app's place.
UpdateController useUpdates(FakePlatform platform) =>
    appUpdates = UpdateController(platform: platform);
