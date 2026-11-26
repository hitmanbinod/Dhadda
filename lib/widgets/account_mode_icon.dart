import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart' show Sizes;
import 'account_icon.dart';

/// The three predefined account modes used by Home.
///
/// Custom and unknown ids deliberately have no mode: they keep the icon their
/// owner picked. All three modes now render through [AccountIcon], so the
/// header, the sheet rows and the picker share one Material glyph family.
enum AccountMode { personal, business, all }

/// Resolves an individual book id to a predefined mode.
/// Custom and unknown ids return null so callers keep their own icon.
AccountMode? accountModeOf(String? ledgerId) => switch (ledgerId) {
  kPersonalLedgerId => AccountMode.personal,
  kBusinessLedgerId => AccountMode.business,
  _ => null,
};

/// Resolves a typed [AccountSelection] to a header mode. Only the combined
/// view and the two built-in books map to a predefined glyph.
AccountMode? accountModeOfSelection(AccountSelection selection) =>
    selection.isAll ? AccountMode.all : accountModeOf(selection.ledgerId);

/// Backwards-compatible wrapper around [AccountIcon] for the three modes.
class AccountModeIcon extends StatelessWidget {
  const AccountModeIcon(
    this.mode, {
    super.key,
    this.size = Sizes.accountIcon,
    this.color,
  });

  final AccountMode mode;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.of(context).textSecondary;
    final key = Key('account-mode-${mode.name}');
    return switch (mode) {
      AccountMode.all => AccountIcon.all(key: key, size: size, color: tint),
      AccountMode.personal => AccountIcon.personal(
        key: key,
        size: size,
        color: tint,
      ),
      AccountMode.business => AccountIcon.business(
        key: key,
        size: size,
        color: tint,
      ),
    };
  }
}
