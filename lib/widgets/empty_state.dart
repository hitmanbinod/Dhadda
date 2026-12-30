import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'tonal_pill_button.dart';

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

  /// One step under a page title; omitted for the one-line form.
  final String? title;

  /// The caption line, in text-secondary.
  final String message;
  final String? actionLabel;

  /// Before the label of an action that makes something ([AppIcons.add]).
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  /// The glyph in the tile; an [iconWidget] is drawn at this size too.
  static const double glyphSize = 32;

  const EmptyState({
    super.key,
    required this.icon,
    this.iconWidget,
    this.title,
    required this.message,
    this.actionLabel,
    this.actionIcon,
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
       actionIcon = null,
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
              child:
                  iconWidget ??
                  AppIcon(icon, size: glyphSize, color: colors.accent),
            ),
            const SizedBox(height: Spacing.lg),
            if (title != null) ...[
              Text(
                title!,
                textAlign: TextAlign.center,
                style: AppType.sectionTitle.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: Spacing.xs),
            ],
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppType.label.copyWith(color: colors.textSecondary),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: Spacing.screen - 2),
              TonalPillButton(
                icon: actionIcon,
                label: actionLabel!,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Where a whole-list empty state sits: no card, centred vertically in the
/// space left between the content above it and the bottom edge ([bottomInset]
/// is the floating nav's inset on the tabs, 0 above a pinned button), with
/// the page's horizontal edges. The ONE place this placement lives; screens
/// pass content, never their own padding or card. Section empties (Home,
/// Insights cards) keep a compact card and do not use this.
class EmptyStateFill extends StatelessWidget {
  const EmptyStateFill({
    super.key,
    required this.icon,
    this.iconWidget,
    this.title,
    required this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.hPad = Spacing.screen,
    this.bottomInset = 0,
    this.wrap,
  });

  final IconData icon;
  final Widget? iconWidget;
  final String? title;
  final String message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final double hPad;
  final double bottomInset;

  /// Wraps the centred state, e.g. in a fade or keyboard-aware padding.
  final Widget Function(BuildContext context, Widget child)? wrap;

  @override
  Widget build(BuildContext context) {
    final state = EmptyState(
      icon: icon,
      iconWidget: iconWidget,
      title: title,
      message: message,
      actionLabel: actionLabel,
      actionIcon: actionIcon,
      onAction: onAction,
      padding: EdgeInsets.zero,
    );
    final child = wrap == null ? state : wrap!(context, state);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, bottomInset),
      child: Center(child: child),
    );
  }
}

/// [EmptyStateFill] as a sliver: fills the rest of the viewport.
class SliverEmptyStateFill extends StatelessWidget {
  const SliverEmptyStateFill({
    super.key,
    required this.icon,
    this.iconWidget,
    this.title,
    required this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.hPad = Spacing.screen,
    this.bottomInset = 0,
    this.wrap,
  });

  final IconData icon;
  final Widget? iconWidget;
  final String? title;
  final String message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final double hPad;
  final double bottomInset;
  final Widget Function(BuildContext context, Widget child)? wrap;

  @override
  Widget build(BuildContext context) {
    return SliverFillRemaining(
      hasScrollBody: false,
      child: EmptyStateFill(
        icon: icon,
        iconWidget: iconWidget,
        title: title,
        message: message,
        actionLabel: actionLabel,
        actionIcon: actionIcon,
        onAction: onAction,
        hPad: hPad,
        bottomInset: bottomInset,
        wrap: wrap,
      ),
    );
  }
}
