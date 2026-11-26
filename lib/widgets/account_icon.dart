import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart' show Sizes;

/// One consistent, finance-themed glyph family for accounts.
///
/// ACCOUNT is whose ledger an entry belongs to (never a payment method).
/// `account_balance` is reserved for the combined "All Accounts" view and is
/// deliberately heavier than every other glyph; `account_circle_outlined` is
/// Personal; Business uses `trending_up` inside a thin rounded-square outline.
/// Custom books render their stored icon key or a single emoji at the same
/// edge length, with no tile, fill or border around the control.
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
    final tint = color ?? AppColors.of(context).accent;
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

  Widget _glyph(Color tint) {
    switch (iconValue) {
      case kAccountIconAll:
        // Filled Material glyph: the only heavy member of the family.
        return Icon(Icons.account_balance, size: size, color: tint);
      case kAccountIconPersonal:
        return Icon(Icons.account_circle_outlined, size: size, color: tint);
      case kAccountIconBusiness:
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                border: Border.all(color: tint, width: Sizes.accountIconStroke),
                borderRadius: BorderRadius.circular(size * 0.28),
              ),
            ),
            Icon(Icons.trending_up, size: size * 0.66, color: tint),
          ],
        );
      default:
        final data = accountIconDataForKey(iconValue);
        return Icon(
          data ?? Icons.account_balance_wallet_outlined,
          size: size,
          color: tint,
        );
    }
  }
}

/// Keeps the emoji field to exactly one user-perceived character (a flag or
/// family emoji is several code points, so `runes` alone is not enough).
String singleAccountEmoji(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.characters.first.toString();
}
