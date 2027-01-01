import 'package:flutter/material.dart';

import '../format.dart';
import '../group_split.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/category_icon.dart';
import '../widgets/category_picker_sheet.dart';
import '../widgets/form/form.dart';
import '../widgets/group_split_sheet.dart';
import '../widgets/group_widgets.dart';
import '../widgets/money_label.dart';
import '../widgets/popup_menu.dart';

/// Add or edit a group expense on one screen: the amount, what it was for, who
/// paid and how it is split. It opens ready to save as paid by you and split
/// equally; every other choice is one row away. A card says what it means for
/// you before it is saved.
class SplitBillScreen extends StatefulWidget {
  final ExpenseStore store;

  /// Null when opened from Ledger: the form then asks which group.
  final String? groupId;
  final GroupExpense? editing;

  const SplitBillScreen({
    super.key,
    required this.store,
    this.groupId,
    this.editing,
  });

  @override
  State<SplitBillScreen> createState() => _SplitBillScreenState();
}

class _SplitBillScreenState extends State<SplitBillScreen> {
  late final TextEditingController _amount;
  late final TextEditingController _title;
  String? _groupId;
  String _payerId = kYouMemberId;
  GroupSplit _split = const GroupSplit();
  DateTime _date = DateTime.now();
  String _categoryId = '';

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _amount = TextEditingController(
      text: editing == null ? '' : amountInputText(editing.total),
    );
    _title = TextEditingController(text: editing?.title ?? '');
    _groupId = widget.groupId ?? latestGroup(widget.store.groups)?.id;
    if (editing == null) return;
    _date = DateTime.fromMillisecondsSinceEpoch(editing.createdAt);
    _categoryId = editing.categoryId;
    _split = GroupSplit.of(editing, _members);
    if (_members.any((m) => m.id == editing.paidByMemberId)) {
      _payerId = editing.paidByMemberId;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    super.dispose();
  }

  Group? get _group {
    for (final g in widget.store.groups) {
      if (g.id == _groupId) return g;
    }
    return null;
  }

  List<GroupMember> get _members => _group?.members ?? const <GroupMember>[];

  /// The typed total; an untouched prefill keeps the stored value exactly.
  double? get _total {
    final editing = widget.editing;
    if (editing != null && _amount.text == amountInputText(editing.total)) {
      return editing.total;
    }
    return readAmount(_amount.text);
  }

  /// What the split still needs. A missing amount needs no message: the empty
  /// box at the top already says it.
  String? get _splitProblem => _total == null
      ? null
      : _split.problem(_total, _members, widget.store.showMoney);

  bool get _canSave =>
      _group != null && _total != null && _splitProblem == null;

  /// Set on the first press so a quick double tap records one expense.
  bool _saving = false;

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    _saving = true;
    var saved = false;
    try {
      saved = await _write();
    } finally {
      _saving = saved;
    }
    if (saved && mounted) Navigator.of(context).pop();
  }

  Future<bool> _write() async {
    final group = _group!;
    final editing = widget.editing;
    final ids = {for (final s in editing?.shares ?? const []) s.memberId: s.id};
    final shares = [
      for (final e in _split.shares(_total!, _members, _payerId).entries)
        GroupShare(
          id: ids[e.key] ?? '',
          memberId: e.key,
          amount: e.value,
          weight: _split.method == kSplitShares ? _split.weightOf(e.key) : 0,
        ),
    ];
    if (editing != null) {
      return widget.store.updateGroupExpense(
        group.id,
        editing.copyWith(
          title: _title.text,
          total: _total!,
          paidByMemberId: _payerId,
          splitMethod: _split.method,
          shares: shares,
          createdAt: _date.millisecondsSinceEpoch,
          categoryId: _categoryId,
        ),
      );
    } else {
      final id = await widget.store.addGroupExpense(
        groupId: group.id,
        title: _title.text,
        total: _total!,
        paidByMemberId: _payerId,
        splitMethod: _split.method,
        shares: shares,
        categoryId: _categoryId,
        date: _date,
      );
      return id.isNotEmpty;
    }
  }

  Future<void> _pickGroup() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showPopupChoice<String>(
      context: context,
      title: 'Group',
      items: [
        for (final g in widget.store.groups)
          PopupItem(
            itemKey: Key('split-group-${g.id}'),
            icon: renderIcon(groupKindIcon(widget.store.groupKindOf(g.kind))),
            label: g.name,
            selected: g.id == _groupId,
            onTap: () => Navigator.of(context).pop(g.id),
          ),
      ],
    );
    if (picked == null || picked == _groupId || !mounted) return;
    // Other people: who paid and the split start over.
    setState(() {
      _groupId = picked;
      _payerId = kYouMemberId;
      _split = const GroupSplit();
    });
  }

  Future<void> _pickPayer() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await pickGroupMember(
      context,
      title: 'Paid by',
      members: _members,
      selectedId: _payerId,
    );
    if (picked != null && mounted) setState(() => _payerId = picked);
  }

  Future<void> _pickSplit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showGroupSplitSheet(
      context,
      store: widget.store,
      members: _members,
      payerId: _payerId,
      total: _total,
      split: _split,
    );
    if (picked != null && mounted) setState(() => _split = picked);
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final day = await pickGroupDate(context, _date);
    if (day != null && mounted) setState(() => _date = day);
  }

  /// A group expense needs no category, so tapping the chosen one clears it.
  Future<void> _pickCategory() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showCategoryPicker(
      context,
      widget.store,
      selectedId: _categoryId,
      caption: _category == null ? null : 'Tap the chosen one to clear it.',
    );
    if (picked == null || !mounted) return;
    setState(() => _categoryId = picked == _categoryId ? '' : picked);
  }

  Category? get _category {
    for (final c in widget.store.categories) {
      if (c.id == _categoryId) return c;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final group = _group;
    final problem = _splitProblem;
    final category = _category;

    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: widget.editing == null ? 'Add expense' : 'Edit expense',
        subtitle: widget.groupId == null ? null : group?.name,
        saveLabel: 'Save',
        onSave: _canSave ? _save : null,
        saveCaption: problem == null
            ? null
            : MoneyLabel(
                problem,
                key: const Key('split-problem'),
                style: AppType.caption.copyWith(color: colors.expense),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            AmountField(
              controller: _amount,
              symbol: widget.store.currencySymbol,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Spacing.block),
            FormGroupCard(
              children: [
                FormRow(
                  icon: AppIcons.note,
                  child: GroupTextField(
                    key: const Key('split-title'),
                    controller: _title,
                    hint: 'What was it for?',
                  ),
                ),
                FormRow(
                  key: const Key('split-category'),
                  icon: category == null ? AppIcons.category : null,
                  iconWidget: category == null
                      ? null
                      : CategoryIcon(
                          category: category,
                          size: DesignTokens.formRowIcon,
                        ),
                  onTap: _pickCategory,
                  child: GroupField(
                    label: 'Category',
                    value: category?.name ?? 'None',
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.block),
            FormGroupCard(
              children: [
                if (widget.groupId == null)
                  FormRow(
                    key: const Key('split-group'),
                    icon: AppIcons.group,
                    onTap: widget.store.groups.length > 1 ? _pickGroup : null,
                    child: GroupField(
                      label: 'Group',
                      value: group?.name ?? 'No group',
                      chevron: widget.store.groups.length > 1,
                    ),
                  ),
                FormRow(
                  key: const Key('split-payer'),
                  icon: AppIcons.person,
                  onTap: group == null ? null : _pickPayer,
                  child: GroupField(
                    label: 'Paid by',
                    value: group?.memberName(_payerId) ?? kYouMemberName,
                  ),
                ),
                FormRow(
                  key: const Key('split-method'),
                  icon: AppIcons.split,
                  onTap: group == null ? null : _pickSplit,
                  child: GroupField(
                    label: 'Split',
                    value: _split.label(_total, _members, _payerId),
                  ),
                ),
                FormRow(
                  key: const Key('split-date'),
                  icon: AppIcons.calendar,
                  onTap: _pickDate,
                  child: GroupField(label: 'Date', value: dayStr(_date)),
                ),
              ],
            ),
            if (_canSave) ...[
              const SizedBox(height: Spacing.block),
              _forYou(colors),
            ],
            const SizedBox(height: AppSpacing.sectionGap),
          ],
        ),
      ),
    );
  }

  /// What saving this does to your own balance.
  Widget _forYou(AppColors colors) {
    final store = widget.store;
    final total = _total!;
    final yours =
        _split.shares(total, _members, _payerId)[kYouMemberId] ?? 0.0;
    final youPaid = _payerId == kYouMemberId;
    final others = roundMoney(total - yours);
    return AppCard(
      key: const Key('split-for-you'),
      child: Column(
        children: [
          _line('Your share', store.showMoney(yours), colors),
          if (youPaid && others > kGroupEpsilon) ...[
            const SizedBox(height: Spacing.sm),
            _line('Others owe you', store.showMoney(others), colors),
          ] else if (!youPaid && yours > kGroupEpsilon) ...[
            const SizedBox(height: Spacing.sm),
            _line(
              'You owe ${_group!.memberName(_payerId)}',
              store.showMoney(yours),
              colors,
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(String label, String value, AppColors colors) => MergeSemantics(
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.body.copyWith(color: colors.textSecondary),
          ),
        ),
        const SizedBox(width: Spacing.md),
        MoneyLabel(
          value,
          style: AppType.value.copyWith(color: colors.textPrimary),
        ),
      ],
    ),
  );
}
