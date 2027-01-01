import 'package:flutter/material.dart';

import '../format.dart';
import '../screens/qr_card_viewer_screen.dart';
import '../screens/qr_cards_screen.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'group_widgets.dart';

/// Records a payment between two members. With [transfer] (a Settle button)
/// it opens filled in, so it takes one tap; without, it asks who paid whom.
Future<void> showGroupSettleSheet(
  BuildContext context,
  ExpenseStore store,
  Group group, {
  GroupTransfer? transfer,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.of(context).surface2,
  barrierColor: SheetStyle.scrimOf(context),
  shape: SheetStyle.shape(context),
  builder: (_) =>
      GroupSettleSheet(store: store, group: group, transfer: transfer),
);

class GroupSettleSheet extends StatefulWidget {
  const GroupSettleSheet({
    super.key,
    required this.store,
    required this.group,
    this.transfer,
  });

  final ExpenseStore store;
  final Group group;
  final GroupTransfer? transfer;

  @override
  State<GroupSettleSheet> createState() => _GroupSettleSheetState();
}

class _GroupSettleSheetState extends State<GroupSettleSheet> {
  final CalculatorHost _calculator = CalculatorHost();
  late final _amount = TextEditingController(
    text: switch (widget.transfer) {
      null => '',
      final t => amountInputText(t.amount),
    },
  );
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  late String _from = widget.transfer?.from ?? _firstOther;
  late String _to = widget.transfer?.to ?? kYouMemberId;

  /// Set on the first press so a quick double tap records one payment.
  bool _saving = false;

  String get _firstOther => widget.group.members
      .map((m) => m.id)
      .firstWhere((id) => id != kYouMemberId, orElse: () => kYouMemberId);

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _calculator.dispose();
    super.dispose();
  }

  String _name(String id) => groupMemberLabel(widget.group, id);

  double? get _value => readAmount(_amount.text);

  bool get _canSave => _from != _to && _value != null;

  Future<void> _pick({required bool from}) async {
    final picked = await pickGroupMember(
      context,
      title: from ? 'From' : 'To',
      members: widget.group.members,
      selectedId: from ? _from : _to,
    );
    if (picked == null || !mounted) return;
    setState(() {
      // Picking the other side's person swaps the two.
      if (from) {
        if (picked == _to) _to = _from;
        _from = picked;
      } else {
        if (picked == _from) _from = _to;
        _to = picked;
      }
    });
  }

  Future<void> _pickDate() async {
    final day = await pickGroupDate(context, _date);
    if (day != null && mounted) setState(() => _date = day);
  }

  /// The pinned cards to show the person paying you, or the list to pick from.
  Future<void> _showQr() async {
    final cards = qrCardsInOrder(widget.store.qrCards);
    final pinned = cards.where((c) => c.isPinned).toList();
    final shown = pinned.isEmpty && cards.length == 1 ? cards : pinned;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => shown.isEmpty
            ? QrCardsScreen(store: widget.store)
            : QrCardViewerScreen(cards: shown),
      ),
    );
  }

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    _saving = true;
    try {
      await widget.store.addGroupSettlement(
        groupId: widget.group.id,
        fromMemberId: _from,
        toMemberId: _to,
        amount: _value!,
        note: _note.text,
        date: _date,
      );
    } catch (_) {
      _saving = false;
      rethrow;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final transfer = widget.transfer;
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: transfer == null
            ? 'Record a payment'
            : groupPaysText(widget.group, transfer),
        subtitle: transfer == null
            ? widget.group.name
            : '${widget.store.showMoney(transfer.amount)} to settle up '
                  'in ${widget.group.name}',
        footer: CalculatorFooter(
          host: _calculator,
          child: FormSheetFooter(
            cta: 'Record payment',
            enabled: _canSave,
            onSave: _save,
            saveKey: const Key('settle-save'),
          ),
        ),
        children: [
          AmountField(
            controller: _amount,
            symbol: widget.store.currencySymbol,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Spacing.md),
          FormGroupCard(
            children: [
              if (transfer == null) ...[
                FormRow(
                  key: const Key('settle-from'),
                  icon: AppIcons.arrowOut,
                  onTap: () => _pick(from: true),
                  child: GroupField(label: 'From', value: _name(_from)),
                ),
                FormRow(
                  key: const Key('settle-to'),
                  icon: AppIcons.arrowIn,
                  onTap: () => _pick(from: false),
                  child: GroupField(label: 'To', value: _name(_to)),
                ),
              ],
              FormRow(
                key: const Key('settle-date'),
                icon: AppIcons.calendar,
                onTap: _pickDate,
                child: GroupField(label: 'Date', value: dayStr(_date)),
              ),
              FormRow(
                icon: AppIcons.note,
                child: GroupTextField(
                  key: const Key('settle-note'),
                  controller: _note,
                  hint: 'Note',
                ),
              ),
              if (_to == kYouMemberId && widget.store.qrCards.isNotEmpty)
                FormRow(
                  key: const Key('settle-show-qr'),
                  icon: AppIcons.qr,
                  onTap: _showQr,
                  child: const GroupField(
                    label: 'Show my QR',
                    value: '',
                    chevronIcon: AppIcons.chevronRight,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
