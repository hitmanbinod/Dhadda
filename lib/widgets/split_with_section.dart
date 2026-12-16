import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'profile_avatar.dart';
import 'section_header.dart';

/// Entry details: who shared this expense. One row per lent-out loan made by
/// Split (avatar, name, Pending / Paid back, the part), then "Your part".
/// Draws nothing while the transaction has no split. [onEdit] is null for a
/// read-only view; [onOpenLoan] opens that loan in Ledger.
class SplitWithSection extends StatelessWidget {
  const SplitWithSection({
    super.key,
    required this.store,
    required this.txn,
    this.onEdit,
    this.onOpenLoan,
  });

  final ExpenseStore store;
  final Txn txn;
  final VoidCallback? onEdit;
  final ValueChanged<Loan>? onOpenLoan;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final loans = store.splitsOf(txn.id);
        if (loans.isEmpty) return const SizedBox.shrink();
        final colors = AppColors.of(context);
        final symbol = store.currencySymbol;
        String show(double v) =>
            moneyOrHidden(v, store.hideBalance, symbol);
        final mine = roundMoney(
          txn.amount - sumMoney(loans.map((l) => l.lent)),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: DesignTokens.detailsReceiptTop),
            SectionHeader(
              'Split with',
              minHeight: onEdit == null ? 0 : Sizes.minTap,
              trailing: onEdit == null
                  ? null
                  : SectionHeaderAction(
                      'Edit',
                      key: const Key('split-with-edit'),
                      onPressed: onEdit,
                    ),
            ),
            SizedBox(
              height:
                  Spacing.md -
                  SectionHeader.extraEach(onEdit == null ? 0 : Sizes.minTap),
            ),
            AppCard.group(
              dividerIndent:
                  Spacing.lg + DesignTokens.lentAvatar + Spacing.md,
              children: [
                for (final l in loans)
                  _row(
                    key: Key('split-with-${l.id}'),
                    colors: colors,
                    avatar: ProfileAvatar(
                      name: l.person,
                      size: DesignTokens.lentAvatar,
                      style: 'initial',
                    ),
                    title: l.person,
                    status: l.settled ? 'Paid back' : 'Pending',
                    amount: show(l.lent),
                    amountColor: l.settled
                        ? colors.textSecondary
                        : colors.income,
                    onTap: onOpenLoan == null ? null : () => onOpenLoan!(l),
                  ),
                _row(
                  key: const Key('split-with-you'),
                  colors: colors,
                  avatar: ProfileAvatar.fromStore(
                    store,
                    size: DesignTokens.lentAvatar,
                  ),
                  title: 'Your part',
                  amount: show(mine < 0 ? 0 : mine),
                  amountColor: colors.textPrimary,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _row({
    required Key key,
    required AppColors colors,
    required Widget avatar,
    required String title,
    String? status,
    required String amount,
    required Color amountColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  if (status != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Spacing.md),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  amount,
                  maxLines: 1,
                  style: AppType.amount.copyWith(color: amountColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
