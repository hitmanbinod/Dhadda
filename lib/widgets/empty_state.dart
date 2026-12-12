import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_icon.dart';

/// Centred empty state: one quiet icon, an optional title, one line, optional
/// action. Three kinds share it:
///
/// * first-use: icon, title, message and the action that fills it;
/// * no matches: the same, with "Clear filters" as the action;
/// * done ([EmptyState.done]): a check, title and message, no action.
///
/// Without a [title] it draws exactly the older icon + one line.
class EmptyState extends StatelessWidget {
  final IconData icon;

  /// Optional replacement glyph, e.g. an SVG brand icon.
  final Widget? iconWidget;

  /// Body size at the row-title weight; omitted for the one-line form.
  final String? title;

  /// The caption line, in text-secondary.
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  const EmptyState({
    super.key,
    required this.icon,
    this.iconWidget,
    this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.symmetric(vertical: Spacing.xl),
  });

  /// The positive kind: a check and nothing to do.
  const EmptyState.done({
    super.key,
    this.title,
    required this.message,
    this.padding = const EdgeInsets.symmetric(vertical: Spacing.xl),
  }) : icon = AppIcons.check,
       iconWidget = null,
       actionLabel = null,
       onAction = null;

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
            if (title != null) ...[
              Text(
                title!,
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: Spacing.xs),
            ],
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
