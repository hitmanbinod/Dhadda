import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../widgets/popup_menu.dart';
import 'sms.dart';

/// Opt-in SMS import shared by Settings and the Home overflow menu.
/// Reads bank/wallet texts, parses candidates and saves only what the user
/// selects (accent label, no tick). The behaviour is unchanged from the
/// original Settings-only helper.
Future<void> scanSmsNow(BuildContext context, ExpenseStore store) async {
  final messenger = ScaffoldMessenger.of(context);
  final allowed = await SmsReader.ensurePermission();
  if (!context.mounted) return;
  if (!allowed) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('SMS permission needed - enable it to scan texts.'),
      ),
    );
    return;
  }
  messenger.showSnackBar(
    const SnackBar(
      content: Text('Reading SMS…'),
      duration: Duration(seconds: 1),
    ),
  );
  final rows = await SmsReader.readInbox(limit: 100);
  if (!context.mounted) return;
  final seen = await SmsReader.importedIds();
  final found = <SmsCandidate>[];
  for (final r in rows) {
    final id = '${r['id'] ?? ''}';
    if (id.isEmpty || seen.contains(id)) continue;
    final c = parseSms(
      id: id,
      sender: '${r['sender'] ?? ''}',
      body: '${r['body'] ?? ''}',
      dateMs: r['date'] is int
          ? r['date'] as int
          : DateTime.now().millisecondsSinceEpoch,
      allowedSenders: store.smsSenders,
    );
    if (c != null) found.add(c);
  }
  if (found.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No new bank/wallet SMS found.')),
    );
    return;
  }
  if (!context.mounted) return;
  final picked = await _pickSmsDialog(context, found);
  if (picked == null || picked.isEmpty || !context.mounted) return;
  for (final c in picked) {
    await store.addTransaction(
      type: c.isIncome ? 'income' : 'expense',
      amount: c.amount,
      accountId: store.accountIdForModeOrDefault(c.mode),
      categoryId: store.categoryRuleFor(
            c.merchant.isEmpty ? c.body : c.merchant,
            c.isIncome ? 'income' : 'expense',
          )?.categoryId ??
          categorizeSms(
            merchant: c.merchant,
            body: c.body,
            candidates: store.categories,
          ),
      date: c.date,
      note: c.merchant.isEmpty ? c.sender : c.merchant,
      mode: c.mode,
    );
  }
  await SmsReader.markImported(picked.map((c) => c.id));
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        'Added ${picked.length} entr${picked.length == 1 ? 'y' : 'ies'} from SMS.',
      ),
    ),
  );
}

Future<List<SmsCandidate>?> _pickSmsDialog(
  BuildContext context,
  List<SmsCandidate> found,
) {
  final picked = {for (final c in found) c.id};
  return showDialog<List<SmsCandidate>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Add ${picked.length} from SMS?'),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: AppPopupPanel.minWidth,
            maxWidth: MediaQuery.sizeOf(ctx).width - 32,
          ),
          child: IntrinsicWidth(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final c in found)
                    PopupMenuRow(
                      label:
                          '${c.isIncome ? '+' : '-'}${money(c.amount)} '
                          '${c.merchant.isEmpty ? c.sender : c.merchant}'
                          ' · ${dayStr(c.date)}',
                      reserveIconSlot: false,
                      selected: picked.contains(c.id),
                      onTap: () => setD(() {
                        if (picked.contains(c.id)) {
                          picked.remove(c.id);
                        } else {
                          picked.add(c.id);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx)
                .pop(found.where((c) => picked.contains(c.id)).toList()),
            child: const Text('Add'),
          ),
        ],
      ),
    ),
  );
}
