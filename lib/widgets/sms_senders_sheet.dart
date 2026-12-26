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

/// "Allowed senders": the SMS senders that are read.
Future<void> showSmsSendersSheet(BuildContext context) => _showList(
  context,
  SmsListSheet(
    title: 'Allowed senders',
    hint: 'For example eSewa',
    fieldLabel: 'Sender',
    addLabel: 'Add sender',
    keyPrefix: 'sms-sender',
    capitalization: TextCapitalization.characters,
    values: (store) => store.smsSenders,
    onChanged: (store, list) => store.setSmsSenders(list),
    clean: (v) => v.trim().length < 2 ? null : v,
  ),
);

/// "My accounts": the wallet numbers and bank accounts that are the owner's.
Future<void> showMyAccountsSheet(BuildContext context) => _showList(
  context,
  SmsListSheet(
    title: 'My accounts',
    hint: 'Wallet number or bank account',
    fieldLabel: 'Number',
    addLabel: 'Add account',
    keyPrefix: 'sms-account',
    keyboardType: TextInputType.text,
    values: (store) => store.ownAccounts,
    onChanged: (store, list) => store.setOwnAccounts(list),
    clean: cleanAccountNumber,
    error: 'Enter a number with at least 4 digits.',
    show: (v) => v.replaceAll('*', '•'),
  ),
);

/// Digits and masks as typed, spaces and dashes dropped; null for anything
/// else or with fewer than 4 digits.
String? cleanAccountNumber(String typed) {
  final number = typed.replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^[0-9Xx*#•]+$').hasMatch(number)) return null;
  if (RegExp(r'[0-9]').allMatches(number).length < 4) return null;
  return number.replaceAll(RegExp(r'[Xx#•]'), '*');
}

Future<void> _showList(BuildContext context, Widget sheet) {
  final store = context.read<ExpenseStore>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: sheet,
    ),
  );
}

/// A field to add a value and the grouped list of the current ones (swipe a
/// row to remove it). The shared sheet hides the screen's snack bar, so the
/// Undo sits inside the sheet.
class SmsListSheet extends StatefulWidget {
  const SmsListSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.fieldLabel,
    required this.addLabel,
    required this.keyPrefix,
    required this.values,
    required this.onChanged,
    required this.clean,
    this.error,
    this.show,
    this.capitalization = TextCapitalization.none,
    this.keyboardType,
  });

  final String title;
  final String hint;
  final String fieldLabel;
  final String addLabel;
  final String keyPrefix;
  final List<String> Function(ExpenseStore) values;
  final Future<void> Function(ExpenseStore, List<String>) onChanged;

  /// The value to keep for what was typed; null refuses it.
  final String? Function(String) clean;

  /// Shown under the field when [clean] refuses; nothing when null.
  final String? error;

  /// How a kept value reads in the list.
  final String Function(String)? show;
  final TextCapitalization capitalization;
  final TextInputType? keyboardType;

  @override
  State<SmsListSheet> createState() => _SmsListSheetState();
}

class _SmsListSheetState extends State<SmsListSheet> {
  final _field = TextEditingController();
  List<String>? _undo;
  String? _removed;
  bool _refused = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  String _shown(String value) => widget.show?.call(value) ?? value;

  Future<void> _add(ExpenseStore store) async {
    final value = widget.clean(_field.text);
    if (value == null) {
      if (widget.error != null) setState(() => _refused = true);
      return;
    }
    _field.clear();
    setState(() {
      _undo = null;
      _refused = false;
    });
    await widget.onChanged(store, [...widget.values(store), value]);
  }

  void _remove(ExpenseStore store, String value) {
    final before = [...widget.values(store)];
    widget.onChanged(store, [
      for (final v in before)
        if (v != value) v,
    ]);
    setState(() {
      _undo = before;
      _removed = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final values = widget.values(store);
    final link = TextButton.styleFrom(
      foregroundColor: colors.accent,
      minimumSize: const Size(Sizes.minTap, Sizes.minTap),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final linkText = AppType.button.copyWith(color: colors.accent);
    return FormSheetShell(
      title: widget.title,
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: true,
        saveKey: Key('${widget.keyPrefix}s-done'),
        showCancel: false,
        onSave: () => Navigator.of(context).pop(),
      ),

      children: [
        FormSheetField(
          fieldKey: Key('${widget.keyPrefix}-field'),
          label: widget.fieldLabel,
          hint: widget.hint,
          controller: _field,
          textCapitalization: widget.capitalization,
          keyboardType: widget.keyboardType,
          trailingIcon: AppIcons.add,
          trailingIconColor: colors.accent,
          onSubmitted: (_) => _add(store),
        ),
        if (_refused)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Semantics(
              liveRegion: true,
              child: Text(
                widget.error!,
                style: AppType.caption.copyWith(color: colors.expense),
              ),
            ),
          ),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: Key('${widget.keyPrefix}-add'),
            onPressed: () => _add(store),
            style: link,
            child: Text(widget.addLabel, style: linkText),
          ),
        ),
        if (values.isNotEmpty) ...[
          const SizedBox(height: Spacing.sm),
          AppCard.group(
            children: [
              for (final v in values)
                SwipeToDelete(
                  key: Key('${widget.keyPrefix}-$v'),
                  onDelete: () => _remove(store, v),
                  // Filled, so a swipe can start anywhere on the row.
                  child: ColoredBox(
                    color: colors.card,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.lg,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _shown(v),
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
                    '${_shown(_removed!)} removed',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  key: Key('${widget.keyPrefix}-undo'),
                  onPressed: () {
                    widget.onChanged(store, _undo!);
                    setState(() => _undo = null);
                  },
                  style: link,
                  child: Text('Undo', style: linkText),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
