import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../updates/update_controller.dart';
import 'top_bar_action.dart';
import 'update_card.dart';

/// The update in every tab's header, left of the tab's own actions: a ring
/// with the percentage while it downloads, filled once it can be installed.
/// Not there at all otherwise. A tap opens the update card.
class UpdateAction extends StatelessWidget {
  const UpdateAction({
    super.key,
    this.height = TopBarTokens.actionTap,
    this.besideTitle = true,
  });

  final double height;

  /// False on Home's header row, which shares no line with a title.
  final bool besideTitle;

  /// Narrower than this, the ring and the eye that shows hidden amounts do
  /// not both fit beside a tab's title; the eye stays.
  static const double _roomForBoth = 380;

  /// Whether [state] puts the ring in the header at all.
  static bool shownFor(UpdateState state) =>
      state is! UpdateNone && state is! UpdateAvailable;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UpdateState>(
      valueListenable: appUpdates.state,
      builder: (context, state, _) {
        if (!shownFor(state)) {
          return const SizedBox.shrink();
        }
        if (besideTitle &&
            MediaQuery.sizeOf(context).width < _roomForBoth &&
            context.select<ExpenseStore, bool>((s) => s.hideBalance)) {
          return const SizedBox.shrink();
        }
        final label = switch (state) {
          UpdateDownloading(:final percent) => 'Update, $percent% downloaded',
          UpdateFailed() => 'Update stopped',
          _ => 'Update ready',
        };
        return TopBarAction(
          key: const Key('header-update'),
          tooltip: label,
          height: height,
          onPressed: () => showUpdateCard(context),
          iconWidget: RepaintBoundary(
            child: CustomPaint(
              size: const Size.square(DesignTokens.noticeRing),
              painter: _RingPainter(
                state,
                AppColors.of(context),
                DefaultTextStyle.of(context).style.fontFamily,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.state, this.colors, this.font);

  final String? font;

  final UpdateState state;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = DesignTokens.noticeRingStroke;
    final centre = size.center(Offset.zero);
    final radius = (size.width - stroke) / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    switch (state) {
      case UpdateDownloading(:final percent):
        canvas.drawCircle(centre, radius, line..color = colors.track);
        canvas.drawArc(
          Rect.fromCircle(center: centre, radius: radius),
          -math.pi / 2,
          2 * math.pi * percent / 100,
          false,
          line..color = colors.accent,
        );
        _text(canvas, centre, '$percent', colors.textPrimary);
      case UpdateFailed():
        canvas.drawCircle(centre, radius, line..color = colors.expense);
        _text(canvas, centre, '!', colors.expense);
      default:
        canvas.drawCircle(
          centre,
          radius + stroke / 2,
          Paint()..color = colors.accent,
        );
        // An arrow up, as wide as it is tall.
        final arrow = Path()
          ..moveTo(centre.dx, centre.dy + 4.6)
          ..lineTo(centre.dx, centre.dy - 4.4)
          ..moveTo(centre.dx - 3.5, centre.dy - 1)
          ..lineTo(centre.dx, centre.dy - 4.4)
          ..lineTo(centre.dx + 3.5, centre.dy - 1);
        canvas.drawPath(
          arrow,
          line
            ..color = colors.onAccent
            ..strokeWidth = 1.9
            ..strokeJoin = StrokeJoin.round,
        );
    }
  }

  void _text(Canvas canvas, Offset centre, String text, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppType.caption.copyWith(
          fontFamily: font,
          fontSize: DesignTokens.noticeRingText,
          height: 1,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, centre - painter.size.center(Offset.zero));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.state != state || old.colors != colors || old.font != font;
}
