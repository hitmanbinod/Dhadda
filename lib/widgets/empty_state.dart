import 'package:flutter/material.dart';

import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_icon.dart';

/// Centred empty state: one quiet icon, one line, optional action.
class EmptyState extends StatelessWidget {
  final IconData icon;

  /// Optional replacement glyph, e.g. an SVG brand icon.
  final Widget? iconWidget;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  const EmptyState({
    super.key,
    required this.icon,
    this.iconWidget,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.symmetric(vertical: Spacing.xl),
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: padding,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconTile(
              style: AppIconTiles.emptyState,
              tint: colors.accent,
              alwaysFilled: true,
              child: iconWidget ??
                  AppIcon(icon, size: AppIconSize.row, color: colors.textSecondary),
            ),
            const SizedBox(height: Spacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: Spacing.xs),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
