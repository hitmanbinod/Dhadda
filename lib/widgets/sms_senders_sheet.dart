import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'add_row.dart';
import 'app_card.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'group_widgets.dart';
import 'settings_row.dart';
import 'swipe_to_delete.dart';
import 'tonal_pill_button.dart';

/// "Allowed senders": the SMS senders that are read.
Future<void> showSmsSendersSheet(BuildContext context) => _showList(
  context,
  SmsListSheet(
    title: 'Allowed senders',
    subtitle:
        'Dhadda reads SMS only from these names. With none here, it reads '
        'every bank.',
    hint: 'Add a sender',
    icon: AppIcons.sms,
    keyPrefix: 'sms-sender',
    capitalization: TextCapitalization.characters,
    values: (store) => store.smsSenders,
    onChanged: (store, list) => store.setSmsSenders(list),
    clean: (v) => v.trim().length < 2 ? null : v.trim(),
    error: 'At least 2 letters',
  ),
);

/// "My accounts": the wallet numbers and bank accounts that are the owner's.
Future<void> showMyAccountsSheet(BuildContext context) => _showList(
  context,
  SmsListSheet(
    title: 'My accounts',
    subtitle: 'Money moved between these is not counted as spending.',
    hint: 'Add a wallet or bank number',
    icon: AppIcons.wallet,
    keyPrefix: 'sms-account',
    keyboardType: TextInputType.text,
    values: (store) => store.ownAccounts,
    onChanged: (store, list) => store.setOwnAccounts(list),
    clean: cleanAccountNumber,
    error: 'At least 4 digits',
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

/// A box to add a value, then the current ones, newest first. The shared sheet
/// hides the screen's snack bar, so Undo stands where the removed row was.
class SmsListSheet extends StatefulWidget {
  const SmsListSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.hint,
    required this.icon,
    required this.keyPrefix,
    required this.values,
    required this.onChanged,
    required this.clean,
    required this.error,
    this.show,
    this.capitalization = TextCapitalization.none,
    this.keyboardType,
  });

  final String title;
  final String subtitle;
  final String hint;
  final IconData icon;
  final String keyPrefix;
  final List<String> Function(ExpenseStore) values;
  final Future<void> Function(ExpenseStore, List<String>) onChanged;

  /// The value to keep for what was typed; null refuses it.
  final String? Function(String) clean;

  /// Shown under the box when [clean] refuses.
  final String error;

  /// How a kept value reads in the list.
  final String Function(String)? show;
  final TextCapitalization capitalization;
  final TextInputType? keyboardType;

  @override
  State<SmsListSheet> createState() => _SmsListSheetState();
}

class _SmsListSheetState extends State<SmsListSheet> {
  final _field = TextEditingController();

  /// The list before the last removal, while its Undo is shown.
  List<String>? _before;
  String? _removed;
  String? _problem;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  String _shown(String value) => widget.show?.call(value) ?? value;

  /// Adds what stands in the box, so Done never drops it. False when it could
  /// not be added; the box then says why.
  bool _add(ExpenseStore store) {
    if (_field.text.trim().isEmpty) return true;
    final value = widget.clean(_field.text);
    final values = widget.values(store);
    final same = values.where(
      (v) => v.toLowerCase() == value?.toLowerCase(),
    );
    if (value == null || same.isNotEmpty) {
      setState(
        () => _problem = value == null
            ? widget.error
            : '${_shown(same.first)} is already here',
      );
      return false;
    }
    _field.clear();
    setState(() => _before = _removed = _problem = null);
    widget.onChanged(store, [...values, value]);
    return true;
  }

  void _remove(ExpenseStore store, String value) {
    final before = [...widget.values(store)];
    Haptics.reject();
    setState(() {
      _before = before;
      _removed = value;
    });
    widget.onChanged(store, [
      for (final v in before)
        if (v != value) v,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    return FormSheetShell(
      title: widget.title,
      subtitle: widget.subtitle,
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: true,
        saveKey: Key('${widget.keyPrefix}s-done'),
        showCancel: false,
        onSave: () {
          if (_add(store)) Navigator.of(context).pop();
        },
      ),
      children: [
        AppCard.rows(
          children: [
            AddRow(
              fieldKey: Key('${widget.keyPrefix}-field'),
              addKey: Key('${widget.keyPrefix}-add'),
              hint: widget.hint,
              controller: _field,
              capitalization: widget.capitalization,
              keyboardType: widget.keyboardType,
              problem: _problem,
              onChanged: (_) {
                if (_problem != null) setState(() => _problem = null);
              },
              onAdd: () => _add(store),
            ),
            for (final v in (_before ?? widget.values(store)).reversed)
              if (v == _removed)
                _removedRow(store, colors, v)
              else
                SwipeToDelete(
                  key: Key('${widget.keyPrefix}-$v'),
                  onDelete: () => _remove(store, v),
                  // Filled, so a swipe can start anywhere on the row.
                  child: ColoredBox(
                    color: colors.card,
                    child: GroupRow(
                      mergeSemantics: false,
                      inset: RemoveRowButton.inset,
                      leading: SettingsIconBadge(widget.icon),
                      title: _shown(v),
                      trailing: RemoveRowButton(
                        key: Key('${widget.keyPrefix}-remove-$v'),
                        name: _shown(v),
                        onPressed: () => _remove(store, v),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }

  Widget _removedRow(ExpenseStore store, AppColors colors, String value) =>
      GroupRow(
        key: Key('${widget.keyPrefix}-removed'),
        mergeSemantics: false,
        inset: const EdgeInsets.symmetric(
          horizontal: Spacing.cardInset,
          vertical: GroupRow.targetInset,
        ),
        leading: SettingsIconBadge(widget.icon, color: colors.textSecondary),
        title: '${_shown(value)} removed',
        titleColor: colors.textSecondary,
        trailing: TonalPillButton(
          key: Key('${widget.keyPrefix}-undo'),
          label: 'Undo',
          compact: true,
          onPressed: () {
            final before = _before;
            setState(() => _before = _removed = null);
            if (before != null) widget.onChanged(store, before);
          },
        ),
      );
}
