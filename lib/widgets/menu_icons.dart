import 'package:flutter/material.dart';

/// Glyphs shared by every menu row. All of them come from the icons already
/// used in the app (Material glyphs / the account icon family); no new assets.
const IconData menuAllIcon = Icons.grid_view_outlined;
const IconData menuBankAllIcon = Icons.account_balance;
const IconData menuReceiptIcon = Icons.receipt_long_outlined;
const IconData menuExpenseIcon = Icons.trending_down;
const IconData menuIncomeIcon = Icons.trending_up;
const IconData menuAddIcon = Icons.add;

/// Payment glyphs. `ewallet` and the legacy `wallet` key share one icon: the
/// app's account "all" glyph, which is already used in the account picker.
IconData menuPaymentIcon(String type) => switch (type) {
      'cash' => Icons.money_outlined,
      'bank' => Icons.account_balance_outlined,
      'card' => Icons.credit_card_outlined,
      'ewallet' || 'wallet' => Icons.account_balance_wallet_outlined,
      'other' => Icons.account_circle_outlined,
      _ => Icons.money_outlined,
    };

/// The type icon trio used by History and Insights, keyed by filter value.
IconData menuTypeIcon(String type) => switch (type) {
      'expense' => menuExpenseIcon,
      'income' => menuIncomeIcon,
      _ => menuReceiptIcon,
    };
