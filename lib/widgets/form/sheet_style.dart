import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/tokens.g.dart';

/// Shared chrome for every add/customise bottom sheet: 28dp top corners, the
/// same scrim and a 40x4dp handle. Presentation only — no data or storage.
abstract final class SheetStyle {
  static ShapeBorder shape(BuildContext context) => RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DesignTokens.accountSheetRadius),
        ),
        side: BorderSide(
          color: AppColors.of(context).cardBorder,
          width: DesignTokens.formDividerWidth,
        ),
      );

  static Color scrimOf(BuildContext context) => AppColors.of(context).shadow
      .withValues(alpha: DesignTokens.accountSheetScrimAlpha);

  static Widget handle(AppColors colors) => Center(
        child: Container(
          width: DesignTokens.formSheetHandleWidth,
          height: DesignTokens.accountSheetHandleHeight,
          decoration: BoxDecoration(
            color: colors.textSecondary.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(
              DesignTokens.accountSheetHandleHeight / 2,
            ),
          ),
        ),
      );
}
