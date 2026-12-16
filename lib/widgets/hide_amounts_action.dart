import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import 'top_bar_action.dart';

/// The header eye of History, Insights and Ledger: one tap hides every amount
/// on every screen, another shows them again. It is the same switch as the
/// eye beside Home's balance and the Hide amounts row in the menu
/// ([ExpenseStore.hideBalance]). The glyph shows what a tap does, as on Home.
class HideAmountsAction extends StatelessWidget {
  const HideAmountsAction({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final hidden = store.hideBalance;
    return TopBarAction(
      icon: hidden ? AppIcons.visible : AppIcons.hidden,
      tooltip: hidden ? 'Show amounts' : 'Hide amounts',
      onPressed: () {
        Haptics.selection();
        store.setHideBalance(!hidden);
      },
    );
  }
}
