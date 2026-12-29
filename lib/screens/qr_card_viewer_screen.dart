// Part 3: full-screen pinned QR. The white plate keeps a saved screenshot
// scannable in dark mode; brightness is raised only while this route is open.
import 'package:flutter/material.dart';

import '../qr_brightness.dart';
import '../qr_cards.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/qr_image.dart';

class QrCardViewerScreen extends StatefulWidget {
  final QrCard card;

  const QrCardViewerScreen({super.key, required this.card});

  @override
  State<QrCardViewerScreen> createState() => _QrCardViewerScreenState();
}

class _QrCardViewerScreenState extends State<QrCardViewerScreen> {
  @override
  void initState() {
    super.initState();
    QrBrightness.raise();
  }

  @override
  void dispose() {
    QrBrightness.restore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageTopBar(title: widget.card.label),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.screen,
                  ),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: DesignTokens.lightSurface,
                        borderRadius: AppShape.of(context).panelRadius,
                      ),
                      child: Semantics(
                        image: true,
                        label: 'QR code for ${widget.card.label}',
                        child: QrImage(path: widget.card.imagePath),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.screen,
                Spacing.md,
                Spacing.screen,
                Spacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    widget.card.label,
                    textAlign: TextAlign.center,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.card.subtitle,
                    textAlign: TextAlign.center,
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
