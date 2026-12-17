import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'form/form_sections.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'swipe_to_delete.dart';

/// "Allowed senders": a field to add a sender and the grouped list of the
/// current ones (swipe a row to remove it). The shared sheet hides the
/// screen's snack bar, so the Undo sits inside the sheet.
Future<void> showSmsSendersSheet(BuildContext context) {
  final store = context.read<ExpenseStore>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: const SmsSendersSheet(),
    ),
  );
}

class SmsSendersSheet extends StatefulWidget {
  const SmsSendersSheet({super.key});

  @override
  State<SmsSendersSheet> createState() => _SmsSendersSheetState();
}

class _SmsSendersSheetState extends State<SmsSendersSheet> {
  final _field = TextEditingController();
  List<String>? _undo;
  String? _removed;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _add(ExpenseStore store) async {
    final v = _field.text;
    if (v.trim().length < 2) return;
    _field.clear();
    setState(() => _undo = null);
    await store.setSmsSenders([...store.smsSenders, v]);
  }

  void _remove(ExpenseStore store, String sender) {
    final before = [...store.smsSenders];
    store.setSmsSenders([
      for (final s in before)
        if (s != sender) s,
    ]);
    setState(() {
      _undo = before;
      _removed = sender;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    return FormSheetShell(
      title: 'Allowed senders',
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: true,
        saveKey: const Key('sms-senders-done'),
        showCancel: false,
        onSave: () => Navigator.of(context).pop(),
      ),

      children: [
        FormSheetField(
          fieldKey: const Key('sms-sender-field'),
          label: 'Sender',
          hint: 'For example eSewa',
          controller: _field,
          textCapitalization: TextCapitalization.characters,
          trailingIcon: AppIcons.add,
          trailingIconColor: colors.accent,
          onSubmitted: (_) => _add(store),
        ),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('sms-sender-add'),
            onPressed: () => _add(store),
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              minimumSize: const Size(Sizes.minTap, Sizes.minTap),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Add sender',
              style: AppType.button.copyWith(color: colors.accent),
            ),
          ),
        ),
        if (store.smsSenders.isNotEmpty) ...[
          const SizedBox(height: Spacing.sm),
          AppCard.group(
            children: [
              for (final s in store.smsSenders)
                SwipeToDelete(
                  key: Key('sms-sender-$s'),
                  onDelete: () => _remove(store, s),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.lg,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          s,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (_undo != null)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '$_removed removed',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('sms-sender-undo'),
                  onPressed: () {
                    store.setSmsSenders(_undo!);
                    setState(() => _undo = null);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: colors.accent,
                    minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Undo',
                    style: AppType.button.copyWith(color: colors.accent),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
