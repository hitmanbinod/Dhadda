import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Quiet pill action: accent-tinted fill, accent label, 44dp high. Used for
/// the Copy / Share / QR row on Link to PC and the Light / Enter code row on
/// the scanner, so the two screens share one control.
class TonalPillButton extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback? onPressed;

  /// Draws the pressed-in "on" look (e.g. the torch is lit).
  final bool selected;

  /// The tint behind the label, shared with [TonalRoundButton].
  static const double tintAlpha = 0.14;

  /// The height of the small pill a list row ends with ([compact]).
  static const double compactHeight = 36;

  /// In a list row (a bill's "Pay"): a 36dp pill inside a 48dp target.
  final bool compact;

  /// The quieter second action of a pair (a goal's "Take out"): field fill,
  /// primary ink.
  final bool neutral;

  /// Above 1, the label wraps in a narrow half of a pair.
  final int maxLines;

  const TonalPillButton({
    super.key,
    this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.compact = false,
    this.neutral = false,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (compact) return _build(context, colors);
    return SizedBox(
      height: Spacing.tapCompact,
      child: _build(
        context,
        colors,
      ),
    );
  }

  Widget _build(BuildContext context, AppColors colors) {
    final text = Text(
      label,
      maxLines: maxLines,
      textAlign: TextAlign.center,
      style: AppType.caption.copyWith(fontWeight: FontWeight.w600),
    );
    final style = FilledButton.styleFrom(
          backgroundColor: selected
              ? colors.accent
              : neutral
              ? colors.field
              : colors.accent.withValues(alpha: tintAlpha),
          foregroundColor: selected
              ? colors.onAccent
              : neutral
              ? colors.textPrimary
              : colors.accent,
          disabledBackgroundColor: colors.field,
          disabledForegroundColor: colors.textSecondary,
          minimumSize: compact
              ? const Size(Sizes.minTap, compactHeight)
              : Size.zero,
          tapTargetSize: compact ? MaterialTapTargetSize.padded : null,
          visualDensity: compact ? VisualDensity.standard : null,
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          shape: const StadiumBorder(),
          elevation: 0,
    );
    final glyph = icon;
    return glyph == null
        ? FilledButton(style: style, onPressed: onPressed, child: text)
        : FilledButton.icon(
            style: style,
            onPressed: onPressed,
            icon: Icon(glyph, size: 18),
            label: text,
          );
  }
}

/// The icon-only companion of [TonalPillButton]: a circle of the same height,
/// tinted with [color], inside a 48dp target.
class TonalRoundButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onPressed;

  const TonalRoundButton({
    super.key,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  /// How far the 48dp target reaches past the circle on each side.
  static const double overhang = (Sizes.minTap - Spacing.tapCompact) / 2;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: color.withValues(alpha: TonalPillButton.tintAlpha),
      foregroundColor: color,
      fixedSize: const Size.square(Spacing.tapCompact),
      minimumSize: const Size.square(Spacing.tapCompact),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    ),
    icon: Icon(icon, size: 20),
  );
}
