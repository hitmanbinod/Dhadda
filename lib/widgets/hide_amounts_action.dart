import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import 'hold_to_peek.dart';
import 'top_bar_action.dart';

/// The header eye of History, Insights and Ledger. It appears only while
/// amounts are hidden (from Home's eye or the Hide amounts menu row), sits
/// left of the tab's own header action, and one tap shows the amounts again,
/// which takes it away. Held, it shows them until let go. It is the same switch as Home's eye
/// ([ExpenseStore.hideBalance]).
class HideAmountsAction extends StatelessWidget {
  const HideAmountsAction({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    if (!store.hidesAmounts) return const SizedBox.shrink();
    return HoldToPeek(
      store: store,
      child: TopBarAction(
        key: const Key('header-show-amounts'),
        icon: store.peeking ? AppIcons.visible : AppIcons.hidden,
        tooltip: 'Show amounts',
        onPressed: () {
          Haptics.selection();
          store.setHideBalance(false);
        },
      ),
    );
  }
}
