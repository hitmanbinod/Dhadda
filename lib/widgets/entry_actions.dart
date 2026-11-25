import 'package:flutter/material.dart';

import '../format.dart';
import '../screens/entry_details_screen.dart';
import '../store.dart';

/// Tap or long-press an entry: open its read-only details page. The edit icon
/// on that page pushes the prefilled form; swipe-delete stays on the list.
Future<void> showEntryActions(
  BuildContext context,
  ExpenseStore store,
  Txn txn,
) async {
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => EntryDetailsScreen(store: store, txn: txn),
    ),
  );
}
