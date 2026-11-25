import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'amount_text.dart';
import 'category_tile.dart';
import 'entry_actions.dart';

/// One event's entries as a collapsible group: a header row (icon, name,
/// entries count, spent total, chevron) and compact indented rows separated
/// by hairlines. Used on Home, in the History entries list and in the Events
/// tab so the same event always looks the same.
class EventBranchGroup extends StatefulWidget {
  final ExpenseStore store;
  final Project project;

  /// This event's entries, newest first (already filtered by the caller).
  final List<Txn> txns;
  final bool initiallyExpanded;

  const EventBranchGroup({
    super.key,
    required this.store,
    required this.project,
    required this.txns,
    this.initiallyExpanded = true,
  });

  @override
  State<EventBranchGroup> createState() => _EventBranchGroupState();
}

class _EventBranchGroupState extends State<EventBranchGroup> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final p = widget.project;
    final spent = widget.txns.fold(0.0, (s, t) => t.isExpense ? s + t.amount : s);
    final accent = p.colorValue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: Radii.iconRadius,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            child: Row(
              children: [
                Container(
                  width: DesignTokens.eventGroupHeaderTile,
                  height: DesignTokens.eventGroupHeaderTile,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: Radii.iconRadius,
                  ),
                  child: Icon(
                    p.iconData,
                    color: accent,
                    size: DesignTokens.eventGroupHeaderIconSize,
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          fontSize: DesignTokens.eventGroupHeaderNameSize,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.txns.length} entries · Spent ${money(spent)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: DesignTokens.eventGroupChevronSize,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: Motion.of(context, Motion.base),
          curve: Motion.ease,
          alignment: Alignment.topCenter,
          // The rows leave the tree when collapsed (a CrossFade would
          // keep them mounted, hiding nothing for real).
          child: _expanded
              ? Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.xs),
                  child: Column(
                    children: [
                      for (final t in widget.txns) _branchRow(t),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _branchRow(Txn t) {
    final colors = AppColors.of(context);
    final store = widget.store;
    final c = store.categoryOf(t.categoryId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 1, color: colors.hairline),
        InkWell(
          onTap: () => showEntryActions(context, store, t),
          child: Padding(
            padding: const EdgeInsets.only(
              left: DesignTokens.eventGroupRowIndent,
              right: Spacing.xs,
              top: Spacing.xs,
              bottom: Spacing.xs,
            ),
            child: Row(
              children: [
                CategoryTile(
                  category: c,
                  size: DesignTokens.eventGroupRowTile,
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.note.isEmpty ? c.name : t.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          fontSize: DesignTokens.eventGroupHeaderNameSize,
                          fontWeight: FontWeight.w500,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${dayStr(t.dateTime)} · '
                        '${store.accountName(t.effectiveAccountId)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                AmountText(t.amount, type: t.type, style: AppType.amount),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
