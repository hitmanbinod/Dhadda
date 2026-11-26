import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../store.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'avatar_photo_editor.dart';
import 'character_avatar.dart';
import 'emoji_picker.dart';
import 'profile_avatar.dart';
import 'segmented_tabs.dart';

/// Bottom-sheet editor for the profile name and avatar. Replaces the old
/// plain AlertDialog and keeps every field in the same live preview.
Future<void> showAccountAvatarSheet(
  BuildContext context,
  ExpenseStore store,
) async {
  final nameCtrl = TextEditingController(text: store.userName);
  var style = ExpenseStore.normalizeAvatarStyle(store.avatarStyle);
  var characterIndex = ExpenseStore.avatarCharacterIndex(store.avatarCharacterId);
  var emoji = store.avatarEmoji;
  var photoPath = store.avatarPhotoPath;
  var photoOriginal = store.avatarPhotoOriginalPath;
  var photoScale = store.avatarPhotoScale;
  var photoDx = store.avatarPhotoOffsetX;
  var photoDy = store.avatarPhotoOffsetY;
  final photoEditor = GlobalKey<AvatarPhotoEditorState>();
  var ring = store.ringColor;
  final colors = AppColors.of(context);

  Future<void> pickPhoto() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return;
    photoPath = image.path;
    photoOriginal = image.path;
    photoScale = 1;
    photoDx = 0;
    photoDy = 0;
  }

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface2,
    barrierColor: colors.shadow.withValues(alpha: 0.35),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(DesignTokens.accountSheetRadius),
      ),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.headingToCard,
              AppSpacing.page,
              MediaQuery.viewInsetsOf(ctx).bottom + AppSpacing.sectionGap,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: AppSpacing.previewTile,
                    height: AppSpacing.labelToValue,
                    decoration: BoxDecoration(
                      color: colors.textSecondary.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(
                        AppSpacing.labelToValue / 2,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                Text(
                  'Account & avatar',
                  style: AppType.title.copyWith(
                    fontSize: DesignTokens.accountSheetTitleSize,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                Center(
                  child: Column(
                    children: [
                      Container(
                        width: 92,
                        height: 92,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Color(
                              ExpenseStore.avatarRingColors[ring] ??
                                  ExpenseStore.avatarRingColors['coral']!,
                            ),
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: ProfileAvatar(
                            name: nameCtrl.text,
                            size: 80,
                            style: style,
                            characterId: '$characterIndex',
                            emoji: emoji,
                            photoPath: photoPath,
                            ringColor: ring,
                            showRing: false,
                          ),
                        ),
                      ),
                      SizedBox(height: AppSpacing.labelToValue),
                      Text(
                        nameCtrl.text.trim().isEmpty
                            ? 'Set your name'
                            : nameCtrl.text.trim(),
                        style: AppType.body.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                TextField(
                  controller: nameCtrl,
                  onChanged: (_) => setD(() {}),
                  textCapitalization: TextCapitalization.words,
                  cursorColor: colors.accent,
                  style: AppType.body.copyWith(color: colors.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Your name',
                    labelStyle: AppType.body.copyWith(
                      color: colors.textSecondary,
                    ),
                    filled: true,
                    fillColor: colors.field,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.input),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                SegmentedTabs(
                  labels: const ['Initial', 'Character', 'Emoji', 'Photo'],
                  selectedIndex: ExpenseStore.avatarStyles.indexOf(style),
                  onChanged: (i) => setD(() {
                    style = ExpenseStore.avatarStyles[i];
                    if (style == 'photo' && photoOriginal.isEmpty) {
                      unawaited(
                        pickPhoto().then((_) => setD(() {})),
                      );
                    }
                  }),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                if (style == 'character')
                  _characterGrid(
                    colors: colors,
                    selected: characterIndex,
                    onPick: (i) => setD(() => characterIndex = i),
                  )
                else if (style == 'emoji')
                  EmojiPicker(
                    key: const Key('avatar-emoji-picker'),
                    searchKey: const Key('avatar-emoji-search'),
                    selected: emoji,
                    onSelected: (value) => setD(() => emoji = value),
                  )
                else if (style == 'photo')
                  photoOriginal.isEmpty
                      ? Center(
                          child: OutlinedButton.icon(
                            key: const Key('avatar-photo-pick'),
                            onPressed: () => unawaited(
                              pickPhoto().then((_) => setD(() {})),
                            ),
                            icon: const Icon(Icons.photo_outlined),
                            label: const Text('Choose photo'),
                          ),
                        )
                      : AvatarPhotoEditor(
                          key: photoEditor,
                          path: photoOriginal,
                          scale: photoScale,
                          offsetX: photoDx,
                          offsetY: photoDy,
                          onFramingChanged: (s, dx, dy) {
                            photoScale = s;
                            photoDx = dx;
                            photoDy = dy;
                          },
                          onChangePhoto: () => unawaited(
                            pickPhoto().then((_) => setD(() {})),
                          ),
                        ),
                SizedBox(height: AppSpacing.headingToCard),
                Text(
                  'Ring colour',
                  style: AppType.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                _ringSwatches(
                  colors: colors,
                  selected: ring,
                  onPick: (key) => setD(() => ring = key),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      key: const Key('settings-account-save'),
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.accent,
                        foregroundColor: colors.onAccent,
                      ),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  if (saved != true || !context.mounted) return;
  var renderedPhoto = photoPath;
  if (style == 'photo' && photoOriginal.isNotEmpty) {
    final exported = await photoEditor.currentState?.exportPng();
    if (exported != null && exported.isNotEmpty) renderedPhoto = exported;
  }
  await store.saveProfile(
    name: nameCtrl.text,
    style: style,
    characterId: '$characterIndex',
    emoji: emoji,
    photoPath: renderedPhoto,
    ring: ring,
    originalPath: photoOriginal.isNotEmpty ? photoOriginal : null,
    photoScale: photoScale,
    photoOffsetX: photoDx,
    photoOffsetY: photoDy,
  );
}

Widget _characterGrid({
  required AppColors colors,
  required int selected,
  required ValueChanged<int> onPick,
}) =>
    GridView.count(
      crossAxisCount: 4,
      crossAxisSpacing: AppSpacing.pickerGap,
      mainAxisSpacing: AppSpacing.pickerGap,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < kAvatarCharacters.length; i++)
          Center(
            child: InkWell(
              key: Key('avatar-character-$i'),
              onTap: () => onPick(i),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i == selected ? colors.accent : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: CharacterAvatar(index: i, size: 64),
                ),
              ),
            ),
          ),
      ],
    );

/// Twelve 40dp swatches in two evenly spaced rows of six. The selection ring
/// uses the on-surface role; every swatch keeps its 2dp border so nothing
/// shifts when the choice changes.
Widget _ringSwatches({
  required AppColors colors,
  required String selected,
  required ValueChanged<String> onPick,
}) {
  final entries = ExpenseStore.avatarRingColors.entries.toList();
  Widget swatch(MapEntry<String, int> entry) => GestureDetector(
        key: Key('avatar-ring-${entry.key}'),
        onTap: () => onPick(entry.key),
        child: Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: entry.key == selected
                  ? colors.textPrimary
                  : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color(entry.value),
            ),
          ),
        ),
      );

  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final start in [0, 6]) ...[
        if (start > 0) const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (final e in entries.skip(start).take(6)) swatch(e)],
        ),
      ],
      if (entries.length > 12)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (final e in entries.skip(12)) swatch(e)],
        ),
    ],
  );
}
