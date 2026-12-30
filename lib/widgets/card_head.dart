import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'money_label.dart';

/// The first line inside a card: its title and, at the end, one quiet thing
/// about it ([CardHeadNote], [CardHeadPill]) or one way out ([CardHeadLink]).
class CardHead extends StatelessWidget {
  const CardHead(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  static const double height = 24;

  /// Down to the first row under it.
  static const double toRows = 6;

  @override
  Widget build(BuildContext context) {
    final trailing = this.trailing;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: height),
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.cardTitle.copyWith(
                  color: AppColors.of(context).textPrimary,
                ),
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: Spacing.sm),
            // The title is never pushed out.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth * 0.62,
              ),
              child: trailing,
            ),
          ],
        ],
      ),
      ),
    );
  }
}

/// "3 days left".
class CardHeadNote extends StatelessWidget {
  const CardHeadNote(this.text, {super.key, this.color});

  final String text;

  /// Null: quiet. The expense colour says something is late.
  final Color? color;

  @override
  Widget build(BuildContext context) => MoneyLabel(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppType.label.copyWith(
      color: color ?? AppColors.of(context).textSecondary,
    ),
  );
}

/// A verdict on a tint of its own colour: "रू 3,900 under plan".
class CardHeadPill extends StatelessWidget {
  const CardHeadPill(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.14 : 0.10),
        borderRadius: Radii.pillRadius,
      ),
      child: MoneyLabel(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppType.label.copyWith(
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
}

/// "See all", with a 48dp target. It lies over the head (see [TitledCard]), so
/// that the target does not push the card's content down.
class CardHeadLink extends StatelessWidget {
  const CardHeadLink(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: Radii.pillRadius,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: Sizes.minTap,
          minHeight: Sizes.minTap,
        ),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          alignment: Alignment.centerRight,
          child: Text(
            text,
            maxLines: 1,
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
