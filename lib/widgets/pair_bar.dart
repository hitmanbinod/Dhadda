import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'balance_card.dart';
import 'money_label.dart';

/// One side of a [PairBar].
class PairItem {
  const PairItem({
    this.key,
    required this.label,
    required this.amount,
    required this.tone,
    this.active = false,
    this.onTap,
  });

  final Key? key;
  final String label;

  /// May be a masked amount; drawn by [MoneyLabel].
  final String amount;

  /// `barIncome` or `barSpent`.
  final Color tone;

  /// With [onTap] the side is a filter; [active] fills it.
  final bool active;
  final VoidCallback? onTap;
}

/// The money bar of a page with two totals (Ledger: To receive, To pay back):
/// the same card as `StatStrip`, with larger figures that start at the left.
class PairBar extends StatelessWidget {
  const PairBar(this.left, this.right, {super.key});

  final PairItem left;
  final PairItem right;

  static const double height = 104;
  static const double _pad = 8;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return HeroCard.bar(
      padding: const EdgeInsets.all(_pad),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: height - 2 * _pad),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _side(context, colors, left, Spacing.md)),
              Container(
                width: 1,
                margin: const EdgeInsets.symmetric(vertical: 20 - _pad),
                // A filled side has an edge of its own.
                color: left.active || right.active ? null : colors.barLine,
              ),
              Expanded(child: _side(context, colors, right, Spacing.screen)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _side(
    BuildContext context,
    AppColors colors,
    PairItem item,
    double inset,
  ) {
    final shape = BorderRadius.circular(
      (AppShape.of(context).panel - _pad).clamp(0, double.infinity),
    );
    final content = Padding(
      padding: EdgeInsets.fromLTRB(inset, Spacing.sm, Spacing.sm, Spacing.sm),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.label.copyWith(color: colors.barMute),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyLabel(
              item.amount,
              maxLines: 1,
              style: AppType.figure.copyWith(color: item.tone),
            ),
          ),
        ],
      ),
    );
    final box = Ink(
      decoration: BoxDecoration(
        color: item.active ? colors.barLine : null,
        borderRadius: shape,
      ),
      child: content,
    );
    if (item.onTap == null) return KeyedSubtree(key: item.key, child: box);
    return MergeSemantics(
      key: item.key,
      child: Semantics(
        button: true,
        selected: item.active,
        child: InkWell(onTap: item.onTap, borderRadius: shape, child: box),
      ),
    );
  }
}
