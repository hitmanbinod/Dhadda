import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'card_head.dart';
import 'money_label.dart';
import 'press_scale.dart';

/// Draws a card's whole inside. [open] says whether it is opened up, and is
/// null in a picture of the card; [padding] is the card's own.
typedef GlanceWhole =
    Widget Function(ValueNotifier<bool>? open, EdgeInsets padding);

/// One of Home's small cards: its name, a figure and a picture of it. Every
/// one has the same parts and the same height, so they line up on Home and can
/// share a [CardStack].
@immutable
class GlanceData {
  const GlanceData({
    required this.figure,
    required this.unit,
    required this.graphic,
    this.meta = '',
    this.metaAlert = false,
    this.verdict = '',
    this.figureEnd = '',
    this.figureAlert = false,
    this.aside,
    this.onTap,
  }) : whole = null;

  /// A card that draws itself and can open up where it stands. Open or closed,
  /// it is as tall as the others. [figure] and [unit] still say in words what it
  /// shows, for the stack's editor.
  const GlanceData.whole({
    required this.figure,
    required this.unit,
    required GlanceWhole this.whole,
  }) : graphic = const SizedBox.shrink(),
       meta = '',
       metaAlert = false,
       verdict = '',
       figureEnd = '',
       figureAlert = false,
       aside = null,
       onTap = null;

  final String figure;

  /// What the figure is: "of रू 850", "by Dec 31".
  final String unit;

  /// Quiet text at the end of the title: "3 days left".
  final String meta;

  /// [meta] says something is late.
  final bool metaAlert;

  /// Instead of [meta], how it is going, on a tint: "रू 3,900 under plan". In
  /// the expense colour when [figureAlert].
  final String verdict;

  /// Quiet text at the end of the figure's row: "Plan रू 35,000".
  final String figureEnd;

  /// Drawn [GlanceMetrics.graphic] high.
  final Widget graphic;

  /// Over plan: the figure in the expense colour.
  final bool figureAlert;

  /// A picture [GlanceMetrics.aside] square on the right instead of one across
  /// the card. The unit then stands under the figure and [graphic] keeps to the
  /// left of the picture.
  final Widget? aside;

  final VoidCallback? onTap;

  final GlanceWhole? whole;
}

/// The parts' heights. They grow with the text size, up to [maxScale]; cards
/// side by side in a stack always agree because all read them here.
class GlanceMetrics {
  const GlanceMetrics._(this.scale);

  factory GlanceMetrics.of(BuildContext context) => GlanceMetrics._(
    (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, maxScale),
  );

  static const double maxScale = 1.6;

  final double scale;

  double get head => CardHead.height * scale;
  double get figure => 36 * scale;
  double get graphic => 136 * scale;

  /// A round picture beside the figure. It does not grow with the text.
  static const double aside = 148;

  /// What is inside the card.
  double get inside => head + Spacing.xs + figure + graphic;

  /// The whole card, its outline included.
  double get card => inside + 2 * Spacing.screen;
}

/// [data] in its own card, under its own [title].
class GlanceCard extends StatefulWidget {
  const GlanceCard({super.key, required this.title, required this.data});

  final String title;
  final GlanceData data;

  @override
  State<GlanceCard> createState() => _GlanceCardState();
}

class _GlanceCardState extends State<GlanceCard> {
  final ValueNotifier<bool> _open = ValueNotifier(false);

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final card = AppCard(
      padding: EdgeInsets.zero,
      onTap: data.onTap,
      child: GlanceBody(
        title: widget.title,
        data: data,
        open: _open,
        padding: kGlancePadding,
      ),
    );
    return data.whole == null ? card : GlancePress(open: _open, child: card);
  }
}

/// The app's press for a card that opens up: closed the whole card answers,
/// open only what is in it.
class GlancePress extends StatelessWidget {
  const GlancePress({super.key, required this.open, required this.child});

  final ValueNotifier<bool> open;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: open,
    child: child,
    builder: (context, open, child) =>
        PressScale(enabled: !open, child: child!),
  );
}

/// Between a small card's edge and its content.
const EdgeInsets kGlancePadding = EdgeInsets.all(Spacing.cardInset);

/// What is inside a [GlanceCard], without the card.
class GlanceBody extends StatelessWidget {
  const GlanceBody({
    super.key,
    required this.title,
    required this.data,
    this.open,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final GlanceData data;

  /// See [GlanceWhole].
  final ValueNotifier<bool>? open;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => switch (data.whole) {
    final whole? => whole(open, padding),
    null => Padding(
      padding: padding,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: GlanceMetrics.maxScale,
        child: SizedBox(
          height: GlanceMetrics.of(context).inside,
          child: _parts(context),
        ),
      ),
    ),
  };

  Widget _parts(BuildContext context) {
    final metrics = GlanceMetrics.of(context);
    final aside = data.aside;
    final head = SizedBox(
      height: metrics.head,
      child: CardHead(title, trailing: _trailing(context)),
    );
    if (aside != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          // On a narrow phone the picture gives way to the words.
          final side = GlanceMetrics.aside.clamp(
            0.0,
            constraints.maxWidth * 0.48,
          );
          return Stack(
            children: [
              Positioned.fill(
                right: side + Spacing.md,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: metrics.head + Spacing.xs),
                    SizedBox(height: metrics.figure, child: _figure(context)),
                    _quiet(context, data.unit),
                    Expanded(child: data.graphic),
                  ],
                ),
              ),
              Positioned(
                right: 0,
                top: metrics.head + Spacing.md,
                bottom: 0,
                width: side,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox.square(dimension: side, child: aside),
                ),
              ),
              head,
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        const SizedBox(height: Spacing.xs),
        SizedBox(
          height: metrics.figure,
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.58,
                  ),
                  child: _figure(context),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(child: _quiet(context, data.unit)),
                if (data.figureEnd.isNotEmpty) ...[
                  const SizedBox(width: Spacing.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.36,
                    ),
                    child: _quiet(context, data.figureEnd),
                  ),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: metrics.graphic, child: data.graphic),
      ],
    );
  }

  Widget? _trailing(BuildContext context) {
    final colors = AppColors.of(context);
    if (data.verdict.isNotEmpty) {
      return CardHeadPill(
        data.verdict,
        color: data.figureAlert ? colors.expense : colors.textSecondary,
      );
    }
    if (data.meta.isEmpty) return null;
    return CardHeadNote(
      data.meta,
      color: data.metaAlert ? colors.expense : null,
    );
  }

  Widget _figure(BuildContext context) {
    final colors = AppColors.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: MoneyLabel(
        data.figure,
        maxLines: 1,
        style: AppType.figure.copyWith(
          color: data.figureAlert ? colors.expense : colors.textPrimary,
        ),
      ),
    );
  }

  Widget _quiet(BuildContext context, String text) => MoneyLabel(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AppType.label.copyWith(color: AppColors.of(context).textSecondary),
  );
}
