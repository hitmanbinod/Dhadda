import 'package:flutter/material.dart';

import '../format.dart';
import '../receipts.dart';
import '../screens/add_screen.dart';
import '../store.dart';

/// Tap an entry: open the shared Add/Edit form prefilled with that entry.
/// Receipts are read before push so the form starts with the stored photos.
Future<void> showEntryActions(
  BuildContext context,
  ExpenseStore store,
  Txn txn,
) async {
  List<String> originalReceipts = [];
  try {
    originalReceipts = await (await ReceiptStore.create()).forEntryPaths(txn.id);
  } catch (_) {}
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => AddScreen(
        onSaved: () {},
        txn: txn,
        initialReceipts: originalReceipts,
      ),
    ),
  );
}
