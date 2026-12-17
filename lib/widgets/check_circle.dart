import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';

/// The round include/exclude check of a list row (Split bill's members): an
/// accent disc with a check when on, a 1.5dp outline when off. Announced as a
/// checked or unchecked item; the row around it owns the tap.
class CheckCircle extends StatelessWidget {
  const CheckCircle({super.key, required this.checked, this.size = 24});

  final bool checked;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      checked: checked,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked ? colors.accent : Colors.transparent,
            border: Border.all(
              color: checked ? colors.accent : colors.textSecondary,
              width: 1.5,
            ),
          ),
          child: checked
              ? Icon(AppIcons.check, size: 16, color: colors.onAccent)
              : null,
        ),
      ),
    );
  }
}
