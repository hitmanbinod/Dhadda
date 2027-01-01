import 'package:flutter/material.dart';

import '../app_card.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import 'tap_to_type.dart';

/// Grouped form card whose separators are inset to the row text, not the
/// card edge. Pair with [FormRow] children.
class FormGroupCard extends StatelessWidget {
  final List<Widget> children;

  const FormGroupCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return AppCard.group(
      dividerIndent: DesignTokens.formRowDividerIndent,
      // Merchant suggestions and category badges must not be cut off.
      clipBehavior: Clip.none,
      children: children,
    );
  }
}

/// One form row: plain leading icon, a 12 dp gap and caller-supplied content.
class FormRow extends StatelessWidget {
  final IconData? icon;

  /// Full widget form of the leading glyph (category/account/emoji icons).
  final Widget? iconWidget;
  final Widget child;
  final VoidCallback? onTap;

  /// Overrides the neutral glyph when a field holds a confirmed value.
  final Color? iconColor;

  /// Centres the glyph on the 56dp input line only, never on the suggestions
  /// that appear underneath it.
  final bool alignIconTop;

  const FormRow({
    super.key,
    this.icon,
    this.iconWidget,
    required this.child,
    this.onTap,
    this.iconColor,
    this.alignIconTop = false,
  }) : assert(icon != null || iconWidget != null);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: DesignTokens.formRowHeight),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          child: Row(
            crossAxisAlignment: alignIconTop
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              SizedBox(
                height: alignIconTop ? DesignTokens.formRowHeight : null,
                child: Center(
                  child:
                      iconWidget ??
                      Icon(
                        icon,
                        size: DesignTokens.formRowIcon,
                        color: iconColor ?? colors.textSecondary,
                      ),
                ),
              ),
              const SizedBox(width: DesignTokens.formRowGap),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
    // A row with nothing to open may hold a text field: all of it types.
    return onTap == null ? TapToType(child: row) : row;
  }
}
