import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../whats_new.dart';
import 'goal_card.dart' show GoalRingPainter;
import 'safe_to_spend_card.dart';

/// A release's picture: three mini phones over a soft gradient, the outer two
/// tilted, the middle one raised. They rise into place 60ms apart.
class WhatsNewHero extends StatefulWidget {
  const WhatsNewHero({super.key, required this.phones})
    : assert(phones.length == 3);

  final List<WhatsNewPhone> phones;

  @override
  State<WhatsNewHero> createState() => _WhatsNewHeroState();
}

class _WhatsNewHeroState extends State<WhatsNewHero>
    with SingleTickerProviderStateMixin {
  static const int _totalMs = 500;
  static const double _tilt = 8 * math.pi / 180;
  static const double _phone = DesignTokens.noticeHeroPhone;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
  );
  late final Animation<double> _left = _at(60);
  late final Animation<double> _centre = _at(0);
  late final Animation<double> _right = _at(120);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.of(context) == Duration.zero) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _at(int startMs) => _c.drive(
    CurveTween(
      curve: Interval(
        startMs / _totalMs,
        (startMs + 380) / _totalMs,
        curve: Easing.emphasizedDecelerate,
      ),
    ),
  );

  /// Moves only: the card is already fading, and a fade inside a fade makes
  /// the GPU draw every phone twice.
  Widget _rise(Animation<double> a, WhatsNewPhone phone) => AnimatedBuilder(
    animation: a,
    builder: (_, c) =>
        Transform.translate(offset: Offset(0, 18 * (1 - a.value)), child: c),
    child: RepaintBoundary(
      child: SizedBox(
        width: _phone,
        child: FittedBox(child: _MiniBody(phone)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final [left, centre, right] = widget.phones;
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(DesignTokens.noticeHeroRadius),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    colors.accent.withValues(alpha: 0.16),
                    colors.card,
                  ),
                  Color.alphaBlend(
                    colors.expense.withValues(alpha: 0.10),
                    colors.card,
                  ),
                ],
              ),
            ),
            child: SizedBox(
              height: DesignTokens.noticeHeroHeight,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    left: 26,
                    top: 21,
                    child: Transform.rotate(
                      angle: -_tilt,
                      child: _rise(_left, left),
                    ),
                  ),
                  Positioned(
                    right: 26,
                    top: 21,
                    child: Transform.rotate(
                      angle: _tilt,
                      child: _rise(_right, right),
                    ),
                  ),
                  Positioned(top: 9, child: _rise(_centre, centre)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frame of one mini phone: 104x196, rounded, outlined in the text colour.
class WhatsNewMiniPhone extends StatelessWidget {
  const WhatsNewMiniPhone({super.key, required this.child});

  final Widget child;
  static const double width = 104;
  static const double height = 196;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.textPrimary, width: 3),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _MiniBody extends StatelessWidget {
  const _MiniBody(this.phone);

  final WhatsNewPhone phone;

  static const _segments = ['Budgets', 'Bills', 'Goals'];

  /// How far along each mini goal is.
  static const _progress = [0.7, 0.45, 0.2];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final WhatsNewPhone(:title, :segment, :safe, :ticks, :selected, :rows) =
        phone;
    return WhatsNewMiniPhone(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppType.body.copyWith(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 7),
            if (safe) ...[_safeCard(colors), const SizedBox(height: 6)],
            if (segment != null) ...[
              _segmented(colors, segment),
              const SizedBox(height: 6),
            ],
            for (var i = 0; i < rows; i++)
              segment == 2
                  ? _goalRow(colors, _progress[i % _progress.length])
                  : _row(
                      colors,
                      pay: segment == 1,
                      ticked: ticks == null ? null : i < ticks,
                      selected: i < selected,
                    ),
          ],
        ),
      ),
    );
  }

  /// Plan's segmented control: one track, the chosen segment tinted.
  Widget _segmented(AppColors colors, int selected) {
    return Container(
      height: 13,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _segments.length; i++)
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(1),
                alignment: Alignment.center,
                decoration: i == selected
                    ? BoxDecoration(
                        color: colors.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                      )
                    : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _segments[i],
                    style: AppType.caption.copyWith(
                      fontSize: 6.5,
                      height: 1,
                      color: i == selected
                          ? colors.accent
                          : colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _safeCard(AppColors colors) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Safe to spend',
            style: AppType.caption.copyWith(
              fontSize: 6,
              height: 1.2,
              color: colors.textSecondary,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'रू 1,240 / day',
              style: AppType.body.copyWith(
                fontSize: 11,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: double.infinity,
            height: 4,
            child: CustomPaint(
              painter: PlanBarPainter(
                spent: 0.34,
                reserved: 0.22,
                spentColor: colors.expense,
                reservedColor: colors.warn,
                track: colors.track,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(Color color, {double? width}) => Container(
    width: width,
    height: 4,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  Widget _rowBox(
    AppColors colors,
    List<Widget> children, {
    bool selected = false,
  }) => Container(
    height: 22,
    margin: const EdgeInsets.only(bottom: 5),
    padding: const EdgeInsets.symmetric(horizontal: 5),
    decoration: BoxDecoration(
      color: selected ? colors.accent : colors.card,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(children: children),
  );

  /// An entry or a bill; a bill ([pay]) ends in the small "Pay" pill, a
  /// message under review in its tick circle.
  Widget _row(
    AppColors colors, {
    required bool pay,
    bool? ticked,
    bool selected = false,
  }) {
    return _rowBox(colors, selected: selected, [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: selected
              ? colors.card
              : colors.accent.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 4),
      Expanded(
        child: _line(
          selected ? colors.onAccent.withValues(alpha: 0.5) : colors.hairline,
        ),
      ),
      const SizedBox(width: 4),
      _line(
        selected ? colors.onAccent : colors.expense.withValues(alpha: 0.7),
        width: pay ? 12 : 18,
      ),
      if (ticked != null) ...[
        const SizedBox(width: 4),
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ticked ? colors.accent : null,
            border: ticked ? null : Border.all(color: colors.textSecondary),
          ),
        ),
      ],
      if (pay) ...[
        const SizedBox(width: 4),
        Container(
          height: 11,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'Pay',
            style: AppType.caption.copyWith(
              fontSize: 6.5,
              height: 1,
              fontWeight: FontWeight.w600,
              color: colors.accent,
            ),
          ),
        ),
      ],
    ]);
  }

  /// A goal: its progress ring, then name and amount.
  Widget _goalRow(AppColors colors, double progress) {
    return _rowBox(colors, [
      SizedBox.square(
        dimension: 14,
        child: CustomPaint(
          painter: GoalRingPainter(
            progress: progress,
            color: colors.accent,
            track: colors.track,
            stroke: 2.5,
          ),
        ),
      ),
      const SizedBox(width: 5),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _line(colors.hairline, width: 40),
            const SizedBox(height: 3),
            _line(colors.hairline, width: 26),
          ],
        ),
      ),
    ]);
  }
}
