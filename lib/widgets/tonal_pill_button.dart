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

  const TonalPillButton({
    super.key,
    this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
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
      maxLines: 1,
      style: AppType.caption.copyWith(fontWeight: FontWeight.w600),
    );
    final style = FilledButton.styleFrom(
          backgroundColor: selected
              ? colors.accent
              : colors.accent.withValues(alpha: 0.14),
          foregroundColor: selected ? colors.onAccent : colors.accent,
          disabledBackgroundColor: colors.field,
          disabledForegroundColor: colors.textSecondary,
          minimumSize: Size.zero,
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
