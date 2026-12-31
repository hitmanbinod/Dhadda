import 'package:flutter/widgets.dart';

import '../theme/app_icons.dart';
import '../theme/dhadda_icons.g.dart';

/// Glyphs shared by every menu row.
const IconData menuAllIcon = DhaddaIcons.gridView;
const IconData menuBankAllIcon = DhaddaIcons.accountBalance;
const IconData menuReceiptIcon = AppIcons.receipt;
const IconData menuExpenseIcon = AppIcons.expense;
const IconData menuIncomeIcon = AppIcons.income;

/// The type icon trio used by History and Insights, keyed by filter value.
IconData menuTypeIcon(String type) => switch (type) {
  'expense' => menuExpenseIcon,
  'income' => menuIncomeIcon,
  _ => menuReceiptIcon,
};
