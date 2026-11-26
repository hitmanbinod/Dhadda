import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../store.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'avatar_character.dart';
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
  var characterId = store.avatarCharacterId;
  var emoji = store.avatarEmoji;
  var photoPath = store.avatarPhotoPath;
  var ring = store.ringColor;
  final colors = AppColors.of(context);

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
                        width: AppSpacing.previewTile + AppSpacing.labelToValue,
                        height: AppSpacing.previewTile + AppSpacing.labelToValue,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.accent, width: 2),
                        ),
                        child: Center(
                          child: ProfileAvatar(
                            name: nameCtrl.text,
                            size: AppSpacing.previewTile,
                            style: style,
                            characterId: characterId,
                            emoji: emoji,
                            photoPath: photoPath,
                            ringColor: ring,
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
                    if (style == 'photo' && photoPath.isEmpty) {
                      unawaited(_pickPhoto((path) => setD(() {
                            photoPath = path;
                            style = 'photo';
                          })));
                    }
                  }),
                ),
                SizedBox(height: AppSpacing.headingToCard),
                if (style == 'character')
                  _characterGrid(
                    colors: colors,
                    selected: characterId,
                    onPick: (id) => setD(() => characterId = id),
                  )
                else if (style == 'emoji')
                  EmojiPicker(
                    key: const Key('avatar-emoji-picker'),
                    searchKey: const Key('avatar-emoji-search'),
                    selected: emoji,
                    onSelected: (value) => setD(() => emoji = value),
                  )
                else if (style == 'photo')
                  Center(
                    child: OutlinedButton.icon(
                      key: const Key('avatar-photo-pick'),
                      onPressed: () => unawaited(
                        _pickPhoto((path) => setD(() {
                          photoPath = path;
                          style = 'photo';
                        })),
                      ),
                      icon: const Icon(Icons.photo_outlined),
                      label: Text(
                        photoPath.isEmpty ? 'Choose photo' : 'Change photo',
                      ),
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
                SizedBox(height: AppSpacing.labelToValue),
                Row(
                  children: [
                    for (final entry in ExpenseStore.avatarRingColors.entries)
                      Padding(
                        padding: const EdgeInsets.only(
                          right: AppSpacing.insightGap,
                        ),
                        child: GestureDetector(
                          key: Key('avatar-ring-${entry.key}'),
                          onTap: () => setD(() => ring = entry.key),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: entry.key == ring
                                  ? Border.all(color: colors.accent, width: 2)
                                  : null,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(
                                AppSpacing.labelToValue,
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(entry.value),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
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
  await store.saveProfile(
    name: nameCtrl.text,
    style: style,
    characterId: characterId,
    emoji: emoji,
    photoPath: photoPath,
    ring: ring,
  );
}

Future<void> _pickPhoto(void Function(String path) onPicked) async {
  final image = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (image == null) return;
  onPicked(image.path);
}

Widget _characterGrid({
  required AppColors colors,
  required String selected,
  required ValueChanged<String> onPick,
}) =>
    GridView.count(
      crossAxisCount: 4,
      crossAxisSpacing: AppSpacing.pickerGap,
      mainAxisSpacing: AppSpacing.pickerGap,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final character in kAvatarCharacters)
          InkWell(
            key: Key('avatar-character-${character.id}'),
            onTap: () => onPick(character.id),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: character.id == selected
                    ? Border.all(color: colors.accent, width: 2)
                    : null,
              ),
              padding: const EdgeInsets.all(AppSpacing.ringGap),
              child: FittedBox(
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: CustomPaint(
                    painter: AvatarCharacterPainter(character),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
