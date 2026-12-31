import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart' show Sizes;
import 'app_icon.dart';

/// One consistent, finance-themed glyph family for accounts.
///
/// ACCOUNT is whose ledger an entry belongs to (never a payment method).
/// The custom tray-and-lines SVG marks the combined "All Accounts" view; Personal is a
/// plain outlined person and Business a plain outlined briefcase. Every glyph
/// is normal weight 400. Custom books render their stored icon key or a single
/// emoji at the same edge length, with no tile, fill or border around the
/// control. Icons are always neutral — the accent is reserved for the selected
/// account's label, primary buttons and selected tile borders.
class AccountIcon extends StatelessWidget {
  const AccountIcon({
    super.key,
    required this.iconType,
    required this.iconValue,
    this.size = Sizes.accountIcon,
    this.color,
    this.semanticLabel,
  });

  factory AccountIcon.all({
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: kAccountIconTypeIcon,
    iconValue: kAccountIconAll,
    size: size,
    color: color,
    semanticLabel: 'All Accounts',
  );

  factory AccountIcon.personal({
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: kAccountIconTypeIcon,
    iconValue: kAccountIconPersonal,
    size: size,
    color: color,
    semanticLabel: 'Personal account',
  );

  factory AccountIcon.business({
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: kAccountIconTypeIcon,
    iconValue: kAccountIconBusiness,
    size: size,
    color: color,
    semanticLabel: 'Business account',
  );

  /// Renders the account's persisted choice, including legacy code points.
  factory AccountIcon.forLedger(
    Ledger ledger, {
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: ledger.iconType,
    iconValue: ledger.iconValue.isEmpty
        ? defaultAccountIconValue(ledger.id)
        : ledger.iconValue,
    size: size,
    color: color,
    semanticLabel: '${ledger.name} account',
  );

  final String iconType;
  final String iconValue;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.of(context).textSecondary;
    final emoji = iconType == kAccountIconTypeEmoji
        ? singleAccountEmoji(iconValue)
        : '';
    return Semantics(
      label: semanticLabel ?? 'Account icon',
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: emoji.isNotEmpty
              ? Text(
                  emoji,
                  maxLines: 1,
                  style: TextStyle(fontSize: size * 0.92, height: 1),
                )
              : _glyph(tint),
        ),
      ),
    );
  }

  Widget _glyph(Color tint) => iconValue == kAccountIconAll
      ? AccountAllGlyph(size: size, color: tint)
      : AppIcon(
        renderIcon(
          accountIconDataForKey(iconValue) ??
              Icons.account_balance_wallet_outlined,
        ),
        size: size,
        color: tint,
      );
}

/// The "All Accounts" glyph: our own stroke SVG, tinted like a font icon and
/// drawn in the same square box as an [Icon] of [size].
class AccountAllGlyph extends StatelessWidget {
  const AccountAllGlyph({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    AppIcons.accountAll,
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// Keeps the emoji field to exactly one user-perceived character (a flag or
/// family emoji is several code points, so `runes` alone is not enough).
String singleAccountEmoji(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.characters.first.toString();
}
