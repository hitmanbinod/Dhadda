import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'group_widgets.dart';
import 'loan_row.dart';
import 'profile_avatar.dart';
import 'section_header.dart';

/// Entry details: who shared this expense. One row per lent-out loan made by
/// Split (avatar, name, Pending / Paid back, the part), then "Your part".
/// Without a split it is one row that starts one. [onEdit] is null for a
/// read-only view, which then draws nothing; [onOpenLoan] opens that loan in
/// Ledger.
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
        final colors = AppColors.of(context);
        if (loans.isEmpty) {
          return onEdit == null ? const SizedBox.shrink() : _invite(colors);
        }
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
            AppCard.rows(
              children: [
                for (final l in loans)
                  LoanRow(
                    key: Key('split-with-${l.id}'),
                    name: l.person,
                    caption: l.settled ? 'Settled' : 'Pending',
                    amount: show(l.lent),
                    amountColor: l.settled
                        ? colors.textSecondary
                        : colors.textPrimary,
                    onTap: onOpenLoan == null ? null : () => onOpenLoan!(l),
                  ),
                LoanRow(
                  key: const Key('split-with-you'),
                  avatar: ProfileAvatar.fromStore(
                    store,
                    size: DesignTokens.lentAvatar,
                    showRing: false,
                  ),
                  name: 'Your part',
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

  Widget _invite(AppColors colors) => Padding(
    padding: const EdgeInsets.only(top: Spacing.block),
    child: AppCard.rows(
      children: [
        GroupRow(
          key: const Key('split-with-someone'),
          onTap: onEdit,
          leading: AppIconTile(
            style: AppIconTiles.person,
            tint: colors.accent,
            alwaysFilled: true,
            child: AppIcon(
              AppIcons.personAdd,
              size: AppIconSize.tile,
              color: colors.accent,
            ),
          ),
          title: 'Split with someone',
          subtitle: 'Each part is added to Ledger',
          trailing: Icon(
            AppIcons.chevronRight,
            size: DesignTokens.formRowIcon,
            color: colors.textSecondary,
          ),
        ),
      ],
    ),
  );
}
