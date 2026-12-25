import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// The key under a chart: a 7dp dot and a 12sp name per series, centred. It
/// wraps rather than overflows.
class ChartKey extends StatelessWidget {
  const ChartKey({super.key, required this.series});

  final List<(Color color, String label)> series;

  @override
  Widget build(BuildContext context) {
    final style = AppType.caption.copyWith(
      fontSize: 12,
      color: AppColors.of(context).textSecondary,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Spacing.lg,
      runSpacing: Spacing.xs,
      children: [
        for (final s in series)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: s.$1, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Flexible(child: Text(s.$2, style: style)),
            ],
          ),
      ],
    );
  }
}
