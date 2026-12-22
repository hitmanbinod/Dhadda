import 'package:flutter/material.dart';

import '../store.dart';
import 'popup_menu.dart';

/// The one currency chooser: Settings and Welcome both open it. Returns the
/// chosen code, or null when dismissed. Saving is the caller's job.
Future<String?> pickCurrency(BuildContext context, ExpenseStore store) {
  return showPopupChoice<String>(
    context: context,
    title: 'Currency',
    items: [
      for (final c in ExpenseStore.currencySymbols.keys)
        PopupItem(
          label: '$c · ${ExpenseStore.currencyNames[c]}',
          selected: store.currency == c,
          onTap: () => Navigator.of(context).pop(c),
        ),
    ],
  );
}
