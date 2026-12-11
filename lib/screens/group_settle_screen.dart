import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/form/form.dart';
import '../widgets/group_widgets.dart';
import '../widgets/popup_menu.dart';
import 'qr_card_viewer_screen.dart';
import 'qr_cards_screen.dart';

/// Record a payment between two members. Suggested payments (the fewest
/// transfers that clear every balance) sit on top: one tap fills the form.
/// Open it only while there is something to settle.
class GroupSettleScreen extends StatefulWidget {
  final ExpenseStore store;
  final String groupId;

  /// Which suggested payment starts filled in.
  final int initial;

  const GroupSettleScreen({
    super.key,
    required this.store,
    required this.groupId,
    this.initial = 0,
  });

  @override
  State<GroupSettleScreen> createState() => _GroupSettleScreenState();
}

class _GroupSettleScreenState extends State<GroupSettleScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  late String _from;
  late String _to;
  int _picked = 0;

  Group get _group =>
      widget.store.groups.firstWhere((g) => g.id == widget.groupId);

  List<GroupTransfer> get _suggested => simplifyDebts(groupBalances(_group));

  @override
  void initState() {
    super.initState();
    final suggested = _suggested;
    _picked = widget.initial < suggested.length ? widget.initial : 0;
    final first = suggested[_picked];
    _from = first.from;
    _to = first.to;
    _amount.text = _plain(first.amount);
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  /// "500" or "333.33": exact, never rounded to whole units.
  static String _plain(double v) {
    final cents = (v * 100).round();
    return cents % 100 == 0
        ? '${cents ~/ 100}'
        : (cents / 100).toStringAsFixed(2);
  }

  String _name(String id) => groupMemberLabel(_group, id);

  void _use(int i, GroupTransfer t) => setState(() {
    _picked = i;
    _from = t.from;
    _to = t.to;
    _amount.text = _plain(t.amount);
  });

  Future<void> _pick(bool from) async {
    final current = from ? _from : _to;
    final picked = await showPopupChoice<String>(
      context: context,
      items: [
        for (final m in _group.members)
          PopupItem(
            icon: AppIcons.person,
            label: m.name,
            selected: m.id == current,
            onTap: () => Navigator.of(context).pop(m.id),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _picked = -1;
      if (from) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  Future<void> _pickDate() async {
    final day = await pickGroupDate(context, _date);
    if (day != null && mounted) setState(() => _date = day);
  }

  /// The pinned card to show the person paying you, or the list to pick from.
  Future<void> _showQr() async {
    final cards = widget.store.qrCards;
    final pinned = cards.where((c) => c.isPinned).firstOrNull;
    final card = pinned ?? (cards.length == 1 ? cards.first : null);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => card == null
            ? QrCardsScreen(store: widget.store)
            : QrCardViewerScreen(card: card),
      ),
    );
  }

  String? get _problem {
    if (_from == _to) return 'Choose two different people';
    if (parseAmount(_amount.text) == null) return 'Enter an amount above 0';
    return null;
  }

  /// Set on the first press so a quick double tap records one payment.
  bool _saving = false;

  Future<void> _save() async {
    if (_problem != null || _saving) return;
    _saving = true;
    try {
      await widget.store.addGroupSettlement(
        groupId: widget.groupId,
        fromMemberId: _from,
        toMemberId: _to,
        amount: parseAmount(_amount.text)!,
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
    final colors = AppColors.of(context);
    final problem = _problem;
    final suggested = _suggested;
    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: 'Settle up',
        saveLabel: 'Save',
        onSave: problem == null ? _save : null,
        saveCaption: problem == null
            ? null
            : Text(
                problem,
                style: AppType.caption.copyWith(color: colors.expense),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            Text(
              'Suggested',
              style: AppType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: Spacing.md),
            AppCard.group(
              dividerIndent: Spacing.lg,
              children: [
                for (var i = 0; i < suggested.length; i++)
                  _suggestion(i, suggested[i], colors),
              ],
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            FormGroupCard(
              children: [
                FormRow(
                  icon: Icons.north_east,
                  onTap: () => _pick(true),
                  child: GroupField(label: 'From', value: _name(_from)),
                ),
                FormRow(
                  icon: Icons.south_west,
                  onTap: () => _pick(false),
                  child: GroupField(label: 'To', value: _name(_to)),
                ),
              ],
            ),
            const SizedBox(height: Spacing.block),
            AmountField(
              controller: _amount,
              symbol: widget.store.currencySymbol,
              onChanged: (_) => setState(() => _picked = -1),
            ),
            const SizedBox(height: Spacing.block),
            FormGroupCard(
              children: [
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
                    child: const GroupField(label: 'Show my QR', value: ''),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sectionGap),
          ],
        ),
      ),
    );
  }

  Widget _suggestion(int i, GroupTransfer t, AppColors colors) {
    final picked = i == _picked;
    return InkWell(
      key: Key('settle-suggestion-$i'),
      onTap: () => _use(i, t),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${_name(t.from)} pays ${_name(t.to)}',
                style: AppType.body.copyWith(
                  fontWeight: picked ? FontWeight.w600 : FontWeight.w400,
                  color: colors.textPrimary,
                ),
              ),
            ),
            Text(
              money(t.amount),
              style: AppType.amount.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(width: Spacing.md),
            Icon(
              picked ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 22,
              color: picked ? colors.accent : colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
