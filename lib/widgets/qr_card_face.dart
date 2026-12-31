import 'package:flutter/material.dart';

import '../qr_cards.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'balance_card.dart';
import 'qr_image.dart';

/// A QR card drawn as a bank card, on Home's balance-card gradient: the name
/// and masked number on the left, the QR on a white plate that scans in dark
/// mode. [QrCardFace.open] is the same card grown to hold up for a scan.
class QrCardFace extends StatelessWidget {
  const QrCardFace({super.key, required this.card}) : open = false;

  const QrCardFace.open({super.key, required this.card}) : open = true;

  final QrCard card;
  final bool open;

  /// The small card's height; its width is the page's.
  static const double height = 196;
  static const double _plate = 112;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ref = card.maskedNumber;
    final name = Text(
      card.label,
      maxLines: open ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.title.copyWith(
        fontSize: 20,
        height: 24 / 20,
        fontWeight: FontWeight.w500,
        color: colors.heroInk,
      ),
    );
    final number = Text(
      ref,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (open ? AppType.body : AppType.label).copyWith(
        color: colors.heroMute,
        fontFeatures: AppType.tabular,
      ),
    );
    if (open) {
      return HeroCard(
        padding: const EdgeInsets.all(Spacing.screen),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            name,
            const SizedBox(height: Spacing.screen),
            AspectRatio(
              aspectRatio: 1,
              child: _QrPlate(
                card: card,
                inset: Spacing.xl,
                radius: Radii.card,
              ),
            ),
            if (card.subtitle.isNotEmpty) const SizedBox(height: Spacing.screen),
            if (card.holder.trim().isNotEmpty)
              Text(
                card.holder,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.title.copyWith(
                  fontSize: 20,
                  height: 26 / 20,
                  fontWeight: FontWeight.w500,
                  color: colors.heroInk,
                ),
              ),
            if (ref.isNotEmpty) number,
          ],
        ),
      );
    }
    return SizedBox(
      height: height,
      child: HeroCard(
        padding: const EdgeInsets.all(Spacing.screen),
        // A card keeps its size: its text grows only so far.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Row(
                  children: [
                    Flexible(child: name),
                    if (card.isPinned) ...[
                      const SizedBox(width: Spacing.sm),
                      Icon(AppIcons.pin, size: 16, color: colors.heroMute),
                    ],
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: _plate + Spacing.md,
                bottom: 0,
                child: number,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: SizedBox.square(
                  dimension: _plate,
                  child: _QrPlate(
                    card: card,
                    inset: Spacing.sm,
                    radius: Radii.input,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrPlate extends StatelessWidget {
  const _QrPlate({
    required this.card,
    required this.inset,
    required this.radius,
  });

  final QrCard card;
  final double inset;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: DesignTokens.lightSurface,
      borderRadius: AppShape.of(context).cornerRadius(radius),
    ),
    child: Padding(
      padding: EdgeInsets.all(inset),
      child: Semantics(
        image: true,
        label: 'QR code for ${card.label}',
        child: QrImage(path: card.imagePath),
      ),
    ),
  );
}
