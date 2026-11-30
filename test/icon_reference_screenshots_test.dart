// Visual regression check for the Account/Avatar reference family. Run with
// --dart-define=SHOT_TAG=before / =after and compare the PNGs in
// build/visual_checks/icon_reference. Structural assertions live in the
// account/form/emoji widget tests; this file only freezes the pixels.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/account_icon.dart';
import 'package:expense/widgets/emoji_picker.dart';
import 'package:expense/widgets/form/form_sections.dart';
import 'package:expense/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (!dir.existsSync()) return;
    final loader = FontLoader('Roboto');
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.ttf') || f.path.contains('condensed')) continue;
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
    final icons = File('${dir.path}/materialicons-regular.otf');
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons');
      final bytes = await icons.readAsBytes();
      iconLoader.addFont(Future.value(ByteData.view(bytes.buffer)));
      await iconLoader.load();
    }
  });

  const tag = String.fromEnvironment('SHOT_TAG', defaultValue: 'capture');
  const seed = Color(0xFF009688);

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('reference icons: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(1000, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(seed, brightness),
          home: Scaffold(
            body: SingleChildScrollView(
              child: RepaintBoundary(
                key: const Key('icon-shot-boundary'),
                child: _ReferenceSheet(seed: seed),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('icon-shot-boundary')),
      );
      final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
      final data = await tester.runAsync(
        () async => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      expect(data, isNotNull);
      final out = Directory('build/visual_checks/icon_reference');
      if (!out.existsSync()) out.createSync(recursive: true);
      File('${out.path}/${tag}_${brightness.name}.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}

class _ReferenceSheet extends StatelessWidget {
  const _ReferenceSheet({required this.seed});

  final Color seed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('AccountIcon', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Row(
            children: [
              AccountIcon.all(),
              SizedBox(width: 12),
              AccountIcon.personal(),
              SizedBox(width: 12),
              AccountIcon.business(),
              SizedBox(width: 12),
              AccountIcon(iconType: 'icon', iconValue: 'wallet'),
              SizedBox(width: 12),
              AccountIcon(iconType: 'emoji', iconValue: '🚀'),
              SizedBox(width: 12),
              AccountIcon(iconType: 'icon', iconValue: 'unknown-key'),
            ],
          ),
          const SizedBox(height: 20),
          const Text('FormIconGrid', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          FormIconGrid(
            choices: [
              const FormIconChoice(key: 'all', icon: Icons.account_balance),
              for (final icon in kIconChoices.take(5))
                FormIconChoice(
                  key: 'code:${icon.codePoint}',
                  icon: icon,
                ),
            ],
            selectedKey: 'code:${kIconChoices.first.codePoint}',
            tint: seed,
            onSelected: (_) {},
            keyPrefix: 'shot-grid',
          ),
          const SizedBox(height: 20),
          const Text('FormPreviewTile', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Row(
            children: [
              FormPreviewTile(icon: kIconChoices.first, tint: seed),
              const SizedBox(width: 12),
              FormPreviewTile(
                icon: Icons.account_balance,
                tint: seed,
                accountKeyValue: 'all',
              ),
              const SizedBox(width: 12),
              FormPreviewTile(
                icon: Icons.category,
                tint: seed,
                accountKeyValue: '🚀',
                iconType: 'emoji',
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text('EmojiPicker / swatches', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          SizedBox(
            height: 180,
            child: EmojiPicker(selected: '🚀', onSelected: (_) {}),
          ),
          FormColourSwatches(
            selected: kColorChoices[0],
            onSelected: (_) {},
            useDefaultLabel: 'Use default',
            onUseDefault: () {},
          ),
          const SizedBox(height: 20),
          const Text('ProfileAvatar', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          const Row(
            children: [
              ProfileAvatar(name: 'D'),
              SizedBox(width: 12),
              ProfileAvatar(name: 'D', style: 'emoji', emoji: '🚀'),
              SizedBox(width: 12),
              ProfileAvatar(name: 'D', style: 'character', characterId: 'short'),
            ],
          ),
        ],
      ),
    );
  }
}
