import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'rolling_amount.dart';

/// One column of a [StatStrip].
class StatItem {
  const StatItem(this.label, this.value, this.color, {this.negative = false});

  final String label;

  /// Magnitude; [negative] draws the minus sign in front of the symbol.
  final double value;
  final Color color;
  final bool negative;
}

/// One card of equal money columns with hairline dividers. Home (Spent,
/// Income, Lent out) and History (Spent, Income, Net) both use it, so the two
/// bars always share one size. The cells of one strip scale TOGETHER: the
/// widest amount decides one shared font size (nothing is scaled while every
/// amount fits), so the numbers always match. The size comes from the target
/// values, so a rolling amount never makes it jitter.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.items, this.masked = false});

  final List<StatItem> items;

  /// Hides every amount (Home's hide-balance eye).
  final bool masked;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = _sharedScale(constraints.maxWidth);
          return Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    height: DesignTokens.homeSectionsStatsDividerHeight,
                    color: colors.hairline,
                  ),
                _cell(colors, items[i], scale),
              ],
            ],
          );
        },
      ),
    );
  }

  /// The text of one amount exactly as the cell draws it (minus, symbol, a
  /// space, tabular number), or the masked dots.
  String _text(StatItem item) => masked
      ? hiddenMoney()
      : '${item.negative ? '\u2212' : ''}${displaySymbol()} '
            '${moneyNumber(item.value)}';

  /// One font-size factor (at most 1) for every cell: the widest amount must
  /// fit its cell. Measured with the same one-line, unscaled text path as
  /// [RollingAmount] and [MoneyText].
  double _sharedScale(double stripWidth) {
    if (items.isEmpty || !stripWidth.isFinite) return 1;
    final cell = (stripWidth - (items.length - 1)) / items.length;
    final avail = cell - 2 * Spacing.lg;
    if (avail <= 0) return 1;
    var widest = 0.0;
    for (final item in items) {
      final painter = TextPainter(
        text: TextSpan(text: _text(item), style: AppType.statValue),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest <= avail ? 1 : avail / widest;
  }

  Widget _cell(AppColors colors, StatItem item, double scale) {
    final base = AppType.statValue;
    final style = base.copyWith(
      color: item.color,
      fontSize: (base.fontSize ?? 17) * scale,
    );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: DesignTokens.homeSectionsStatsPadV,
        ),
        child: Column(
          children: [
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontSize: DesignTokens.homeSectionsStatsLabelSize,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: DesignTokens.homeSectionsStatsLabelGap),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: masked
                  ? Text(
                      hiddenMoney(),
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      style: style,
                    )
                  : RollingAmount(
                      value: item.value,
                      digitsStyle: style,
                      negative: item.negative,
                      semanticsLabel:
                          '${item.negative ? '−' : ''}${money(item.value)}',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
