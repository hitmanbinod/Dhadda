import 'package:flutter/material.dart';

import '../app_card.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';

/// Grouped form card whose separators are inset to the row text, not the
/// card edge. Pair with [FormRow] children.
class FormGroupCard extends StatelessWidget {
  final List<Widget> children;

  const FormGroupCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return AppCard.group(
      dividerIndent: DesignTokens.formRowDividerIndent,
      children: children,
    );
  }
}

/// One form row: plain leading icon, a 12 dp gap and caller-supplied content.
class FormRow extends StatelessWidget {
  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;

  const FormRow({
    super.key,
    required this.icon,
    required this.child,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: DesignTokens.formRowHeight,
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          child: Row(
            children: [
              Icon(
                icon,
                size: DesignTokens.formRowIcon,
                color: colors.textSecondary,
              ),
              const SizedBox(width: DesignTokens.formRowGap),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
