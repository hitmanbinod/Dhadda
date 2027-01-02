import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';

/// A whole as one 12dp bar of parts, largest first, 3dp apart. A part too small
/// to see keeps [_least], taken from the others.
class PartsBar extends StatelessWidget {
  const PartsBar({super.key, required this.parts, this.thickness = height});

  final List<(double value, Color color)> parts;

  /// Thinner only on the smaller type of an A4 page.
  final double thickness;

  static const double height = 12;
  static const double _gap = 3;
  static const double _least = 4;

  /// The shade of part [i]: the accent, then steps of it towards the track.
  static Color shade(AppColors colors, int i) => Color.lerp(
    colors.accent,
    colors.track,
    const [0.0, 0.38, 0.62, 0.78][math.min(i, 3)],
  )!;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final p in parts) if (p.$1 > 0) p];
    final total = shown.fold(0.0, (sum, p) => sum + p.$1);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: Radii.pillRadius,
        child: SizedBox(
          height: thickness,
          child: total <= 0
              ? ColoredBox(color: AppColors.of(context).track)
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final room =
                        constraints.maxWidth - _gap * (shown.length - 1);
                    final wide = [
                      for (final p in shown)
                        math.max(_least, p.$1 / total * room),
                    ];
                    final all = wide.fold(0.0, (sum, w) => sum + w);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, p) in shown.indexed) ...[
                          if (i > 0) const SizedBox(width: _gap),
                          AnimatedContainer(
                            duration: Motion.of(
                              context,
                              const Duration(milliseconds: 300),
                            ),
                            curve: Motion.ease,
                            width: wide[i] / all * room,
                            color: p.$2,
                          ),
                        ],
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}
