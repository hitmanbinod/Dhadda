import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Fixed bottom action for form screens: a full-width accent button with a
/// soft scrim above it. It clears the system inset and lifts above the
/// keyboard; a null [onPressed] renders the disabled (field-fill) look.
class PinnedSaveBar extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const PinnedSaveBar({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final enabled = onPressed != null;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final system = MediaQuery.paddingOf(context).bottom;
    final bottom = keyboard > 0
        ? keyboard + DesignTokens.formSaveBottomGap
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
          child: Semantics(
            button: true,
            enabled: enabled,
            child: SizedBox(
              height: DesignTokens.formSaveHeight,
              child: Material(
                color: enabled ? colors.accent : colors.field,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  child: Center(
                    child: Text(
                      label,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.formSaveLabelSize,
                        fontWeight: FontWeight.w600,
                        color: enabled ? colors.onAccent : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
