import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'money_label.dart';
import 'rolling_amount.dart';
import 'tab_carry.dart';

/// "↑ 8% vs November": a part's change from [was]; [newLabel] when there was
/// none before.
String changeLine({
  required double now,
  required double was,
  required String than,
  String newLabel = 'New',
}) {
  if (was <= 0) return newLabel;
  final pct = ((now - was) / was * 100).round();
  if (pct == 0) return 'Same as $than';
  return '${pct > 0 ? '↑' : '↓'} ${percentText(pct.abs())} vs $than';
}

/// One part of a total: a name with a line under it, its share, the amount,
/// and a 6dp share line in the part's own colour. "Where it went", "How you
/// pay" and the other lists of parts are all made of it.
class ShareRow extends StatelessWidget {
  const ShareRow({
    super.key,
    required this.tint,
    required this.title,
    required this.value,
    required this.hidden,
    required this.share,
    required this.fraction,
    this.subtitle,
    this.onTap,
    this.semanticsLabel,
  });

  /// The share line's colour.
  final Color tint;

  final String title;
  final String? subtitle;
  final double value;
  final bool hidden;

  /// "23%".
  final String share;

  /// 0..1, the length of the share line.
  final double fraction;

  final VoidCallback? onTap;
  final String? semanticsLabel;

  /// Above and below the row; a card's rows end with [padBottom] of their own.
  static const double padTop = 6;
  static const double padBottom = 8;

  /// The amounts of a short list line up from here.
  static const double _amountMin = 88;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final quiet = AppType.label.copyWith(color: colors.textSecondary);
    final figure = AppType.value.copyWith(color: colors.textPrimary);
    return Semantics(
      button: onTap != null,
      label: onTap != null ? semanticsLabel : null,
      child: InkWell(
        onTap: onTap == null ? null : () => TabCarry.from(context, onTap!),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.cardInset,
            padTop,
            Spacing.cardInset,
            padBottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CarryLabel(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: figure,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: quiet,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    Text(share, maxLines: 1, style: quiet),
                    const SizedBox(width: Spacing.md),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: _amountMin,
                        maxWidth: math.max(
                          _amountMin,
                          constraints.maxWidth * 0.42,
                        ),
                      ),
                      child: Align(
                        widthFactor: 1,
                        heightFactor: 1,
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: hidden
                              ? MoneyLabel(hiddenMoney(), style: figure)
                              : RollingAmount(
                                  value: value,
                                  digitsStyle: figure,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Spacing.sm),
              _ShareLine(
                fraction: fraction,
                color: tint,
                track: colors.track,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareLine extends StatelessWidget {
  const _ShareLine({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: Radii.pillRadius,
    child: SizedBox(
      key: const Key('share-line'),
      height: 6,
      child: ColoredBox(
        color: track,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: fraction.clamp(0.0, 1.0)),
          duration: Motion.of(context, const Duration(milliseconds: 300)),
          curve: Motion.ease,
          builder: (context, shown, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: shown,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: Radii.pillRadius,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// "2 more categories": the parts left out of a list. A tap opens them in
/// place.
class MoreSharesRow extends StatelessWidget {
  const MoreSharesRow({super.key, required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.minTap),
        child: Center(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: AppType.label.copyWith(
              fontWeight: FontWeight.w500,
              color: AppColors.of(context).accent,
            ),
          ),
        ),
      ),
    ),
  );
}
