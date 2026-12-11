import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';

/// The one delete badge: a red disc with a small cross, sitting just inside the
/// top-right corner of the thing it removes (a category tile being edited, a
/// receipt photo). Place it in a [Stack] with [RemoveBadge.positioned].
///
/// Clearing a text field or closing a window is not a delete and does not use
/// this.
class RemoveBadge extends StatelessWidget {
  final VoidCallback onTap;
  final String label;

  const RemoveBadge({super.key, required this.onTap, required this.label});

  /// The badge at its standard inset from the top-right corner.
  static Widget positioned({
    Key? key,
    required VoidCallback onTap,
    required String label,
  }) {
    return Positioned(
      top: DesignTokens.formCategoryBadgeInset,
      right: DesignTokens.formCategoryBadgeInset,
      child: RemoveBadge(key: key, onTap: onTap, label: label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: label,
      child: SizedBox(
        width: DesignTokens.formCategoryBadgeSize,
        height: DesignTokens.formCategoryBadgeSize,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: colors.expense,
              shape: BoxShape.circle,
              border: Border.all(color: colors.background, width: 1.5),
            ),
            child: Icon(
              AppIcons.close,
              size: AppIconLiterals.addBadgeClose,
              color: colors.onAccent,
            ),
          ),
        ),
      ),
    );
  }
}
