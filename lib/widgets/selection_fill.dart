import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';

/// The accent fill of a selected row. [builder] gets how far the fill is in
/// (0 to 1) to move its ink to `onAccent` with it.
class SelectionFill extends StatelessWidget {
  const SelectionFill({
    super.key,
    required this.selected,
    required this.builder,
  });

  final bool selected;
  final Widget Function(BuildContext context, double t) builder;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: selected ? 1 : 0),
      duration: Motion.of(context, Motion.fast),
      curve: Motion.ease,
      builder: (context, t, _) => ColoredBox(
        color: colors.accent.withValues(alpha: t),
        child: builder(context, t),
      ),
    );
  }
}
