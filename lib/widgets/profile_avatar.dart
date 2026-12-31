import 'package:flutter/material.dart';

import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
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
    this.ringColor,
    this.showRing = true,
  });

  /// Builds the avatar directly from the store, so every header renders the
  /// exact same data the Account & avatar sheet saved.
  factory ProfileAvatar.fromStore(
    ExpenseStore store, {
    Key? key,
    double size = 44,
    bool showRing = true,
  }) =>
      ProfileAvatar(
        key: key,
        name: store.userName,
        size: size,
        showRing: showRing,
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

  /// Your own colour. Null for other people: they have none, so their initial
  /// takes the theme's accent.
  final String? ringColor;

  /// The sheet preview draws its own 2dp ring around the 80dp avatar, so the
  /// widget's ring is suppressed there to avoid a double border.
  final bool showRing;

  String get initial {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'D';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  Widget _initialText(AppColors colors) => Text(
    initial,
    style: AppType.title.copyWith(
      fontSize: size * 0.4,
      fontWeight: FontWeight.w700,
      color: ringColor == null ? colors.accent : colors.textPrimary,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final own = ringColor;
    final ring = own == null
        ? colors.accent
        : Color(
            ExpenseStore.avatarRingColors[own] ??
                ExpenseStore.avatarRingColors['coral']!,
          );
    final resolved = ExpenseStore.normalizeAvatarStyle(style);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ring.withValues(alpha: own == null ? 0.12 : 0.18),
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
        // A photo whose file is gone (a restored backup, another install)
        // shows the initial instead of an empty ring.
        'photo' when photoPath.isNotEmpty => ClipOval(
            child: Image(
              image: avatarPhotoProvider(photoPath),
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, _, _) =>
                  Center(child: _initialText(colors)),
            ),
          ),
        _ => _initialText(colors),
      },
    );
  }
}

/// The one account avatar used in every tab header: Home's ringed
/// [ProfileAvatar] built straight from the store, so photo, initial and ring
/// match Home exactly on History, Insights and Ledger too. Home's greeting row
/// passes no [onTap] because it already owns the tap; the other tabs pass
/// their settings action and get this app's standard button semantics.
class AccountAvatarButton extends StatelessWidget {
  const AccountAvatarButton({
    super.key,
    required this.store,
    this.onTap,
    this.tooltip = 'Settings',
    this.semanticLabel = 'Open settings',
  });

  final ExpenseStore store;
  final VoidCallback? onTap;

  /// Home's scrolled bar uses the avatar as its menu button.
  final String tooltip;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final avatar = ProfileAvatar.fromStore(
      store,
      size: DesignTokens.homeAvatar,
    );
    final action = onTap;
    if (action == null) return avatar;
    return Padding(
      padding: const EdgeInsets.only(left: TopBarTokens.avatarGap),
      child: Transform.translate(
        offset: const Offset(TopBarTokens.avatarShift, 0),
        child: Tooltip(
          message: tooltip,
          child: Semantics(
            button: true,
            label: semanticLabel,
            child: SizedBox.square(
              dimension: Sizes.minTap,
              child: Material(
                type: MaterialType.transparency,
                child: InkResponse(
                  onTap: action,
                  radius: Sizes.minTap / 2,
                  child: Center(child: avatar),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The avatar of the wide layout's bar, with a 48 dp tap target.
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
                  size: DesignTokens.homeAvatar,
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
