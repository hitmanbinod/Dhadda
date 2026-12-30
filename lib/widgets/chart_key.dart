import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// How a series is drawn, and so how its key looks.
enum ChartMark { bar, line, dashed }

/// The key under a chart: a square or a stroke and a name per series, from the
/// left. It wraps rather than overflows.
class ChartKey extends StatelessWidget {
  const ChartKey({super.key, required this.series});

  final List<(Color color, String label, ChartMark mark)> series;

  @override
  Widget build(BuildContext context) {
    final style = AppType.label.copyWith(
      color: AppColors.of(context).textSecondary,
    );
    return Wrap(
      spacing: Spacing.lg,
      runSpacing: Spacing.xs,
      children: [
        for (final (color, label, mark) in series)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              switch (mark) {
                ChartMark.bar => _box(color, 10, 10, 3),
                ChartMark.line => _box(color, 16, 3, 2),
                ChartMark.dashed => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _box(color, 6, 2, 0),
                    const SizedBox(width: 4),
                    _box(color, 6, 2, 0),
                  ],
                ),
              },
              SizedBox(width: mark == ChartMark.bar ? 6 : Spacing.sm),
              Flexible(child: Text(label, style: style)),
            ],
          ),
      ],
    );
  }

  static Widget _box(Color color, double w, double h, double radius) =>
      Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}
