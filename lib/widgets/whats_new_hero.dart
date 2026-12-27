import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/typography.dart';
import 'goal_card.dart' show GoalRingPainter;
import 'safe_to_spend_card.dart';

/// Builds the three mini phone screens (left, centre, right) of a release's
/// hero. The card frames, tilts and animates them. A version with no entry
/// here shows no hero panel.
typedef WhatsNewHero = List<Widget> Function(BuildContext context);

const Map<String, WhatsNewHero> kWhatsNewHeroes = {
  '1.13.0': whatsNewHero113,
  '1.12.1': whatsNewHero112,
  '1.12.0': whatsNewHero112,
  '1.11.0': whatsNewHero111,
  '1.10.0': whatsNewHero110,
};

/// 1.13: Settings, a statement looked over, the entries it adds.
List<Widget> whatsNewHero113(BuildContext context) => const [
  _MiniBody(title: 'Backup', rows: 5),
  _MiniBody(title: 'From eSewa', ticks: 4, rows: 6),
  _MiniBody(title: 'Poush 2083', safe: true, rows: 4),
];

/// 1.12: History, several entries selected in it, the group they went to.
List<Widget> whatsNewHero112(BuildContext context) => const [
  _MiniBody(title: 'History', rows: 6),
  _MiniBody(title: '3 selected', selected: 3, rows: 6),
  _MiniBody(title: 'Flatmates', rows: 3),
];

/// 1.11: the owner's accounts, the SMS review, the entries it adds.
List<Widget> whatsNewHero111(BuildContext context) => const [
  _MiniBody(title: 'My accounts', rows: 3),
  _MiniBody(title: 'From SMS', ticks: 3, rows: 5),
  _MiniBody(title: 'Poush 2083', safe: true, rows: 4),
];

/// 1.10: Plan's bills, Safe to spend on Home, Plan's goals.
List<Widget> whatsNewHero110(BuildContext context) => const [
  _MiniBody(title: 'Plan', segment: 1, rows: 3),
  _MiniBody(title: 'Poush 2083', safe: true, rows: 4),
  _MiniBody(title: 'Plan', segment: 2, rows: 3),
];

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
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _MiniBody extends StatelessWidget {
  const _MiniBody({
    required this.title,
    this.segment,
    this.safe = false,
    this.ticks,
    this.selected = 0,
    required this.rows,
  });

  final String title;

  /// The chosen Plan segment: 1 draws bill rows, 2 goal rows. Null is Home.
  final int? segment;
  final int rows;
  final bool safe;

  /// Rows end in a tick circle, the first this many filled. Null draws none.
  final int? ticks;

  /// How many rows, from the top, are filled as selected entries.
  final int selected;

  static const _segments = ['Budgets', 'Bills', 'Goals'];

  /// How far along each mini goal is.
  static const _progress = [0.7, 0.45, 0.2];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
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
              _segmented(colors, segment!),
              const SizedBox(height: 6),
            ],
            for (var i = 0; i < rows; i++)
              segment == 2
                  ? _goalRow(colors, _progress[i % _progress.length])
                  : _row(
                      colors,
                      pay: segment == 1,
                      ticked: ticks == null ? null : i < ticks!,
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
