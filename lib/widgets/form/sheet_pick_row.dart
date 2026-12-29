import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/shape.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import 'form_sections.dart';

/// A sheet field that opens a picker: the shared field's box, label and value,
/// with an optional [leading] tile. Null [onTap] dims it.
class SheetPickRow extends StatelessWidget {
  const SheetPickRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.leading,
  });

  final String label;
  final String value;
  final IconData icon;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = onTap == null ? colors.textSecondary : colors.textPrimary;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppShape.of(context).cornerRadius(formFieldRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: formFieldHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.xs,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: AppShape.of(context).cornerRadius(formFieldRadius),
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: Spacing.md),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppType.caption.copyWith(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(fontSize: 16, color: ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Icon(icon, size: 18, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two sheet fields side by side; stacked when large text would squeeze them.
class SheetPair extends StatelessWidget {
  const SheetPair(this.first, this.second, {super.key});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(10) > 13) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: Spacing.md),
          second,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: Spacing.sm),
        Expanded(child: second),
      ],
    );
  }
}
