import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'safe_to_spend_card.dart';
import '../theme/app_icons.dart';

/// Builds the three mini phone screens (left, centre, right) of a release's
/// hero. The card frames, tilts and animates them. A version with no entry
/// here shows no hero panel.
typedef WhatsNewHero = List<Widget> Function(BuildContext context);

const Map<String, WhatsNewHero> kWhatsNewHeroes = {'1.10.0': whatsNewHero110};

/// 1.10: the Plan page's bills, Safe to spend on Home, the pinned day card.
List<Widget> whatsNewHero110(BuildContext context) => const [
  _MiniBody(
    title: 'Plan',
    pills: [
      _Pill('Budgets'),
      _Pill('Bills', kind: _PillKind.selected),
    ],
    rows: 3,
    paid: 1,
  ),
  _MiniBody(title: 'Poush 2083', safe: true, rows: 4),
  _MiniBody(
    title: 'History',
    pills: [
      _Pill('Clear · 1', kind: _PillKind.clear),
      _Pill('All time', kind: _PillKind.selected),
      _Pill('Type'),
    ],
    stat: true,
    rows: 2,
  ),
];

enum _PillKind { plain, selected, clear }

class _Pill {
  const _Pill(this.label, {this.kind = _PillKind.plain});
  final String label;
  final _PillKind kind;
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
    this.pills = const [],
    this.stat = false,
    this.safe = false,
    this.rows = 0,
    this.paid,
  });

  final String title;
  final List<_Pill> pills;
  final bool stat;
  final int rows;

  /// When set, rows are bills: each ends in a check circle, the first [paid]
  /// of them filled.
  final int? paid;
  final bool safe;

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
            if (pills.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      for (final p in pills) ...[
                        _pill(colors, p),
                        const SizedBox(width: 3),
                      ],
                    ],
                  ),
                ),
              ),
            if (pills.isNotEmpty) const SizedBox(height: 6),
            if (stat) ...[_statCard(colors), const SizedBox(height: 6)],
            for (var i = 0; i < rows; i++)
              _row(colors, check: paid == null ? null : i < paid!),
          ],
        ),
      ),
    );
  }

  Widget _pill(AppColors colors, _Pill p) {
    final Color fill;
    final Color line;
    final Color text;
    switch (p.kind) {
      case _PillKind.clear:
        fill = colors.textPrimary;
        line = colors.textPrimary;
        text = colors.background;
      case _PillKind.selected:
        fill = colors.accent.withValues(alpha: 0.16);
        line = colors.accent;
        text = colors.accent;
      case _PillKind.plain:
        fill = const Color(0x00000000);
        line = colors.textSecondary.withValues(alpha: 0.42);
        text = colors.textSecondary;
    }
    return Container(
      height: 11,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: line, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p.kind == _PillKind.clear) ...[
            AppIcon(AppIcons.close, size: 6, color: text),
            const SizedBox(width: 1),
          ],
          Text(
            p.label,
            style: AppType.caption.copyWith(
              fontSize: 6.5,
              height: 1,
              color: text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(AppColors colors) {
    Widget cell(String a, String b, Color? tint, {bool first = false}) {
      return Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: first
                ? null
                : Border(left: BorderSide(color: colors.hairline)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  a,
                  style: AppType.caption.copyWith(
                    fontSize: 6,
                    height: 1.1,
                    color: colors.textSecondary,
                  ),
                ),
                Text(
                  b,
                  style: AppType.caption.copyWith(
                    fontSize: 7.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: tint ?? colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          cell('Thu', '17 Dec', null, first: true),
          cell('Spent', 'रू 50.65', colors.expense),
          cell('Income', 'रू 0', colors.income),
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

  Widget _row(AppColors colors, {bool? check}) {
    return Container(
      height: 22,
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: colors.accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: colors.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Container(
            width: check == null ? 18 : 12,
            height: 4,
            decoration: BoxDecoration(
              color: colors.expense.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          if (check != null) ...[
            const SizedBox(width: 4),
            AppIcon(
              check ? AppIcons.radioOn : AppIcons.radioOff,
              size: 9,
              color: check ? colors.accent : colors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }
}
