import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/shape.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'card_head.dart';

/// A card that carries its own title and whose rows run to its edges. [note]
/// or [onSeeAll] stands at the end of the title.
class TitledCard extends StatelessWidget {
  const TitledCard({
    super.key,
    required this.title,
    required this.children,
    this.note,
    this.onSeeAll,
    this.link = 'See all',
    this.onTap,
    this.bottom = 0,
  });

  final String title;

  /// Under the title, edge to edge; each brings its own sides
  /// ([Spacing.cardInset]).
  final List<Widget> children;
  final String? note;
  final VoidCallback? onSeeAll;

  /// What the link says.
  final String link;

  /// The whole card is a button.
  final VoidCallback? onTap;

  /// Space under the last child.
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final seeAll = onSeeAll;
    final head = math.max(
      CardHead.height,
      MediaQuery.textScalerOf(context).scale(CardHead.height),
    );
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.only(bottom: bottom),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  Spacing.cardInset,
                  Spacing.cardInset,
                  // Room for the link, which lies over the head.
                  seeAll == null ? Spacing.cardInset : 88,
                  0,
                ),
                child: CardHead(
                  title,
                  trailing: note == null ? null : CardHeadNote(note),
                ),
              ),
              ...children,
            ],
          ),
          if (seeAll != null)
            Positioned(
              // Its 48dp target is centred on the title line.
              top: Spacing.cardInset - (Sizes.minTap - head) / 2,
              right: Spacing.cardInset,
              child: CardHeadLink(link, onTap: seeAll),
            ),
        ],
      ),
    );
  }
}

/// A card that has nothing to show yet: the outline of what will be there, one
/// line, and the way to start.
class BlankCard extends StatelessWidget {
  const BlankCard({
    super.key,
    required this.picture,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.onTap,
  });

  final Widget picture;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(
        Spacing.cardInset,
        Spacing.xl - 1,
        Spacing.cardInset,
        Spacing.cardInset,
      ),
      child: Column(
        children: [
          ExcludeSemantics(child: picture),
          const SizedBox(height: Spacing.lg),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppType.cardTitle.copyWith(color: colors.textPrimary),
          ),
          const SizedBox(height: Spacing.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 270),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AppType.label.copyWith(color: colors.textSecondary),
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: Spacing.lg - 2),
            _action(context, colors),
          ],
        ],
      ),
    );
  }

  /// 44dp to look at, 48dp to touch.
  Widget _action(BuildContext context, AppColors colors) => TextButton(
    onPressed: onAction,
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
      tapTargetSize: MaterialTapTargetSize.padded,
      backgroundColor: colors.accentTint,
      foregroundColor: colors.accent,
      shape: const StadiumBorder(),
      textStyle: AppType.value.inFont(context),
    ),
    child: Text(actionLabel!),
  );
}

/// The picked row of a card's list: a tinted panel that stops short of the
/// card's edges, with the row's content where it was.
class PickedRow extends StatelessWidget {
  const PickedRow({super.key, required this.picked, required this.child});

  final bool picked;
  final Widget child;

  static const double _margin = 8;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _margin - 1),
    child: AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      curve: Motion.ease,
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.screen - _margin,
      ),
      decoration: BoxDecoration(
        color: picked
            ? AppColors.of(context).accentTint
            : AppColors.of(context).accentTint.withValues(alpha: 0),
        borderRadius: AppShape.of(context).innerRadius,
      ),
      child: child,
    ),
  );
}
