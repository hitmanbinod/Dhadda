import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../sync/permissions.dart';
import '../store.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_snack_bar.dart';
import 'avatar_name_field.dart';
import 'avatar_photo_editor.dart';
import 'character_avatar.dart';
import 'photo_menu_button.dart';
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
  // Style to restore when the photo is removed. It is persisted so removing a
  // photo in a later session still returns to the style used before it.
  var previousStyle = style == 'photo'
      ? ExpenseStore.normalizeAvatarStyle(store.avatarPreviousStyle)
      : style;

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
      builder: (ctx, setD) {
        final media = MediaQuery.of(ctx);

        Future<void> handlePhotoAction(PhotoAction action) async {
          if (action == PhotoAction.remove) {
            setD(() {
              photoPath = '';
              photoOriginal = '';
              photoScale = 1;
              photoDx = 0;
              photoDy = 0;
              style = previousStyle;
            });
            AppSnackBar.show(ctx, 'Photo removed');
            return;
          }
          if (action == PhotoAction.camera) {
            final granted = await Permissions.ensureCamera();
            if (!granted) {
              if (ctx.mounted) AppSnackBar.show(ctx, 'Camera access denied');
              return;
            }
          }
          final image = await ImagePicker().pickImage(
            source: action == PhotoAction.camera
                ? ImageSource.camera
                : ImageSource.gallery,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 80,
          );
          if (image == null || !ctx.mounted) return;
          setD(() {
            if (style != 'photo') previousStyle = style;
            style = 'photo';
            photoPath = image.path;
            photoOriginal = image.path;
            photoScale = 1;
            photoDx = 0;
            photoDy = 0;
          });
        }

        Widget photoMenu({required bool hasPhoto}) => PhotoMenuButton(
              key: const Key('avatar-photo-menu'),
              onSelected: handlePhotoAction,
              hasPhoto: hasPhoto,
            );

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Let the sheet hug its content (Initial/Character/Emoji are
                // short) and only grow to the 92% cap for taller tabs such as
                // Photo. Expanded here would pin every tab to full height and
                // leave a large empty gap above the footer.
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.headingToCard,
                      AppSpacing.page,
                      AppSpacing.sectionGap,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: AppSpacing.previewTile,
                            height: AppSpacing.labelToValue,
                            decoration: BoxDecoration(
                              color: colors.textSecondary
                                  .withValues(alpha: 0.3),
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
                                          ExpenseStore.avatarRingColors[
                                              'coral']!,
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
                                textAlign: TextAlign.center,
                                style: AppType.body.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: AppSpacing.headingToCard),
                        AvatarNameField(
                          controller: nameCtrl,
                          onChanged: (_) => setD(() {}),
                        ),
                        SizedBox(height: AppSpacing.headingToCard),
                        SegmentedTabs(
                          labels: const [
                            'Initial',
                            'Character',
                            'Emoji',
                            'Photo',
                          ],
                          selectedIndex:
                              ExpenseStore.avatarStyles.indexOf(style),
                          onChanged: (i) => setD(() {
                            if (style != 'photo') previousStyle = style;
                            style = ExpenseStore.avatarStyles[i];
                            if (style != 'photo') previousStyle = style;
                          }),
                        ),
                        SizedBox(
                          height: style == 'emoji'
                              ? AppSpacing.page
                              : AppSpacing.headingToCard,
                        ),
                        if (style == 'character')
                          _CharacterPager(
                            selected: characterIndex,
                            onPick: (i) => setD(() => characterIndex = i),
                          )
                        else if (style == 'emoji')
                          EmojiPicker(
                            key: const Key('avatar-emoji-picker'),
                            selected: emoji,
                            recent: store.recentAccountEmoji,
                            onSelected: (value) => setD(() => emoji = value),
                          )
                        else if (style == 'photo')
                          photoOriginal.isEmpty
                              ? SizedBox(
                                  width: double.infinity,
                                  height: 188,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Container(
                                        width: 188,
                                        height: 188,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: colors.cardBorder,
                                            width: 2,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.photo_outlined,
                                          size: 40,
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.topRight,
                                        child: photoMenu(hasPhoto: false),
                                      ),
                                    ],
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
                                  menuButton: photoMenu(hasPhoto: true),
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
                        const SizedBox(height: AppSpacing.headingToCard),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    0,
                    AppSpacing.page,
                    16 + media.viewInsets.bottom,
                  ),
                  child: Row(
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
                ),
              ],
            ),
          ),
        );
      },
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
    originalPath: photoOriginal,
    photoScale: photoScale,
    photoOffsetX: photoDx,
    photoOffsetY: photoDy,
    previousStyle: previousStyle,
  );
}

/// The 16 approved characters, eight per page. The grid keeps a fixed height
/// so swiping between pages never resizes the sheet.
class _CharacterPager extends StatefulWidget {
  const _CharacterPager({required this.selected, required this.onPick});

  final int selected;
  final ValueChanged<int> onPick;

  @override
  State<_CharacterPager> createState() => _CharacterPagerState();
}

class _CharacterPagerState extends State<_CharacterPager> {
  // 64dp avatar + 3dp padding on both sides + a 2dp border on both sides.
  static const double _tile = 64 + 2 * AppSpacing.ringGap + 2 * 2;
  static const double _gap = 8;
  static const double _gridHeight = _tile * 2 + _gap;
  static const double _gridWidth = _tile * 4 + _gap * 3;

  late final PageController _controller;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = widget.selected ~/ kCharactersPerPage;
    _controller = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _cell(AppColors colors, int index) => Center(
        child: InkWell(
          key: Key('avatar-character-$index'),
          onTap: () => widget.onPick(index),
          child: Container(
            width: _tile,
            height: _tile,
            padding: const EdgeInsets.all(AppSpacing.ringGap),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color:
                    index == widget.selected ? colors.accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: Center(
              child: SizedBox(
                width: 64,
                height: 64,
                child: CharacterAvatar(index: index, size: 64),
              ),
            ),
          ),
        ),
      );

  Widget _pageGrid(AppColors colors, int page) {
    final start = page * kCharactersPerPage;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: _gridWidth,
        height: _gridHeight,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var row = 0; row < 2; row++) ...[
              if (row > 0) const SizedBox(height: _gap),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var col = 0; col < 4; col++) ...[
                    if (col > 0) const SizedBox(width: _gap),
                    _cell(colors, start + row * 4 + col),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _gridHeight,
          child: PageView(
            key: const Key('avatar-character-pages'),
            controller: _controller,
            onPageChanged: (page) => setState(() => _page = page),
            children: [
              for (var page = 0; page < kCharacterPageCount; page++)
                _pageGrid(colors, page),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.labelToValue),
        SizedBox(
          height: 6,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var page = 0; page < kCharacterPageCount; page++)
                AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: page == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: page == _page
                        ? colors.accent
                        : colors.textSecondary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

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
