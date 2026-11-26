import 'package:flutter/material.dart';

import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'character_avatar.dart';
import 'avatar_photo_stub.dart'
    if (dart.library.io) 'avatar_photo_io.dart';

/// Profile avatar. The four styles are `initial`, `character`, `emoji` and
/// `photo`; the chosen ring colour surrounds every one of them (including the
/// small Home header avatar).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.style = 'initial',
    this.characterId = '0',
    this.emoji = '',
    this.photoPath = '',
    this.ringColor = 'coral',
    this.showRing = true,
  });

  /// Builds the avatar directly from the store, so every header renders the
  /// exact same data the Account & avatar sheet saved.
  factory ProfileAvatar.fromStore(
    ExpenseStore store, {
    Key? key,
    double size = 44,
  }) =>
      ProfileAvatar(
        key: key,
        name: store.userName,
        size: size,
        style: store.avatarStyle,
        characterId: store.avatarCharacterId,
        emoji: store.avatarEmoji,
        photoPath: store.avatarPhotoPath,
        ringColor: store.ringColor,
      );

  final String name;
  final double size;
  final String style;
  final String characterId;
  final String emoji;
  final String photoPath;
  final String ringColor;

  /// The sheet preview draws its own 2dp ring around the 80dp avatar, so the
  /// widget's ring is suppressed there to avoid a double border.
  final bool showRing;

  String get initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'D';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ring = Color(
      ExpenseStore.avatarRingColors[ringColor] ??
          ExpenseStore.avatarRingColors['coral']!,
    );
    final resolved = ExpenseStore.normalizeAvatarStyle(style);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ring.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: showRing ? Border.all(color: ring, width: 2) : null,
      ),
      child: switch (resolved) {
        // The approved painter owns its own uniform scale, optical centring
        // and circular clip: only a plain SizedBox may wrap it.
        'character' => SizedBox(
            width: size,
            height: size,
            child: CharacterAvatar(
              index: ExpenseStore.avatarCharacterIndex(characterId),
              size: size,
            ),
          ),
        'emoji' when emoji.isNotEmpty => Center(
            child: Text(
              emoji,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: size * 0.5, height: 1),
            ),
          ),
        'photo' when photoPath.isNotEmpty => ClipOval(
            child: Image(
              image: avatarPhotoProvider(photoPath),
              width: size,
              height: size,
              fit: BoxFit.cover,
            ),
          ),
        _ => Text(
            initial,
            style: AppType.title.copyWith(
              fontSize: size * 0.4,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
      },
    );
  }
}

/// 40 dp avatar with a 48 dp tap target (56 dp unscaled in the collapsing
/// top bar, so it still clears 48 dp after the bar's 0.88 trailing scale).
class SettingsAvatarButton extends StatelessWidget {
  const SettingsAvatarButton({
    super.key,
    required this.name,
    required this.onTap,
    this.style = 'initial',
    this.characterId = '0',
    this.emoji = '',
    this.photoPath = '',
    this.ringColor = 'coral',
    this.tapSize = Sizes.minTap,
  });

  factory SettingsAvatarButton.fromStore(
    ExpenseStore store, {
    Key? key,
    required VoidCallback? onTap,
    double tapSize = Sizes.minTap,
  }) =>
      SettingsAvatarButton(
        key: key,
        name: store.userName,
        style: store.avatarStyle,
        characterId: store.avatarCharacterId,
        emoji: store.avatarEmoji,
        photoPath: store.avatarPhotoPath,
        ringColor: store.ringColor,
        onTap: onTap,
        tapSize: tapSize,
      );

  final String name;
  final String style;
  final String characterId;
  final String emoji;
  final String photoPath;
  final String ringColor;
  final VoidCallback? onTap;
  final double tapSize;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Settings',
      child: Semantics(
        button: true,
        label: 'Open settings',
        child: SizedBox(
          width: tapSize,
          height: tapSize,
          child: Material(
            type: MaterialType.transparency,
            child: InkResponse(
              onTap: onTap,
              radius: tapSize / 2,
              child: Center(
                child: ProfileAvatar(
                  name: name,
                  size: 40,
                  style: style,
                  characterId: characterId,
                  emoji: emoji,
                  photoPath: photoPath,
                  ringColor: ringColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
