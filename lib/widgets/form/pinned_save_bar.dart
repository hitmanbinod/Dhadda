import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Fixed bottom action for form screens: a full-width accent button with a
/// soft scrim above it. It clears the system inset and lifts above the
/// keyboard; a null [onPressed] renders the disabled (field-fill) look.
class PinnedSaveBar extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  /// Optional caption shown 8 dp above the button (used for form errors).
  final Widget? caption;

  /// Optional row directly above the caption and the button (the calculator
  /// keys while an amount box has the focus).
  final Widget? above;

  /// Replaces the Save button (and [above]) while the keyboard is up: the
  /// done row of `FormScaffold`. The caption stays.
  final Widget? keyboardRow;

  /// Optional row directly under the button (Welcome's "Restore a backup").
  final Widget? below;

  const PinnedSaveBar({
    super.key,
    required this.label,
    required this.onPressed,
    this.caption,
    this.above,
    this.keyboardRow,
    this.below,
  });

  /// Snackbar inset that lands a prompt just above the button. The scaffold
  /// already clears the system inset, so that part is taken off.
  static double snackInset(BuildContext context) {
    final system = MediaQuery.viewPaddingOf(context).bottom;
    return DesignTokens.formSaveHeight +
        math.max(DesignTokens.formSaveBottomGap, system) -
        system +
        Spacing.sm;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final system = MediaQuery.paddingOf(context).bottom;
    // The gesture area stays excluded even while the IME is open: viewInsets
    // and padding are additive, not alternatives.
    final bottom = keyboard > 0
        ? keyboard + system + DesignTokens.formSaveBottomGap
        : math.max(DesignTokens.formSaveBottomGap, system);
    final radius = BorderRadius.circular(DesignTokens.formSaveRadius);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: DesignTokens.formSaveScrimHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  colors.background,
                  colors.background.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            DesignTokens.formSaveSideMargin,
            DesignTokens.formSaveTopGap,
            DesignTokens.formSaveSideMargin,
            bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (above != null && keyboardRow == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: above!,
                ),
              if (caption != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: caption!,
                ),
              if (keyboardRow != null)
                keyboardRow!
              else
                SizedBox(
                  width: double.infinity,
                  height: DesignTokens.formSaveHeight,
                  child: FilledButton(
                    onPressed: onPressed,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accent,
                      disabledBackgroundColor: colors.field,
                      foregroundColor: colors.onAccent,
                      disabledForegroundColor: colors.textSecondary,
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(borderRadius: radius),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.md,
                      ),
                      textStyle: AppType.body.inFont(context).copyWith(
                        fontSize: DesignTokens.formSaveLabelSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: Text(label),
                  ),
                ),
              if (below != null)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.sm),
                  child: below!,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
