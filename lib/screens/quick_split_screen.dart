import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../format.dart';
import '../group_split.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/category_icon.dart';
import '../widgets/category_picker_sheet.dart';
import '../widgets/choice_grid.dart';
import '../widgets/form/form.dart';
import '../widgets/group_people.dart';
import '../widgets/group_split_sheet.dart';
import '../widgets/group_widgets.dart';
import '../widgets/money_label.dart';
import '../widgets/split_sheet.dart';

/// Splits a new bill with anyone, without a group. It opens as paid by You and
/// split equally. Paid by you, it saves the expense and one lent loan per
/// person; paid by someone else, only what you owe them. Pops true once saved.
class QuickSplitScreen extends StatefulWidget {
  const QuickSplitScreen({super.key, required this.store});

  final ExpenseStore store;

  @override
  State<QuickSplitScreen> createState() => _QuickSplitScreenState();
}

class _QuickSplitScreenState extends State<QuickSplitScreen> {
  final _amount = TextEditingController();
  final _title = TextEditingController();
  final _peopleCard = GlobalKey<GroupPeopleCardState>();
  final _people = BillPeople();

  /// Fixed for this form, so trying again never adds the expense twice.
  final _id = const Uuid().v4();
  String _payerId = kYouMemberId;
  GroupSplit _split = const GroupSplit();
  DateTime _date = DateTime.now();
  String? _categoryId;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    super.dispose();
  }

  List<GroupMember> get _members => _people.members;

  double? get _total => readAmount(_amount.text);

  bool get _youPaid => _payerId == kYouMemberId;

  /// The chosen category, or the one a rule gives for what was typed.
  Category? get _category {
    final id =
        _categoryId ??
        widget.store.categoryRuleFor(_title.text, 'expense')?.categoryId;
    return widget.store.categories.where((c) => c.id == id).firstOrNull;
  }

  Map<String, double> get _shares =>
      _split.shares(_total ?? 0, _members, _payerId);

  String? get _splitProblem => _total == null
      ? null
      : _split.problem(_total, _members, widget.store.showMoney);

  /// What is still needed before this can be saved; null when nothing is.
  String? get _missing {
    if (_members.length < 2) return 'Add who you split with';
    if (_youPaid) {
      if (_people.parts(_shares).isEmpty) return 'Nobody else has a share';
      if (_category == null) return 'Choose a category';
    } else if ((_shares[kYouMemberId] ?? 0) <= 0) {
      return 'You have no share to pay back';
    }
    return null;
  }

  bool get _canSave =>
      _total != null && _splitProblem == null && _missing == null;

  /// Who will owe whom once this is saved.
  String get _result {
    final money = widget.store.showMoney;
    if (!_youPaid) {
      final payer = _members.firstWhere((m) => m.id == _payerId).name;
      return 'You owe $payer ${money(_shares[kYouMemberId]!)}';
    }
    final parts = _people.parts(_shares);
    if (parts.length == 1) {
      return '${parts.single.person} owes you ${money(parts.single.amount)}';
    }
    final who = parts.length == 2
        ? '${parts.first.person} and ${parts.last.person}'
        : '${parts.length} people';
    return parts.every((p) => sameMoney(p.amount, parts.first.amount))
        ? '$who each owe you ${money(parts.first.amount)}'
        : '$who owe you ${money(sumMoney(parts.map((p) => p.amount)))}';
  }

  void _remove(GroupMember member) => setState(() {
    _people.remove(member);
    if (_payerId == member.id) _payerId = kYouMemberId;
  });

  Future<void> _pickCategory() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showCategoryPicker(
      context,
      widget.store,
      selectedId: _category?.id ?? '',
    );
    if (picked != null && mounted) setState(() => _categoryId = picked);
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

  Future<void> _save() async {
    // A name still in the box changes the parts: show them before saving.
    final people = _peopleCard.currentState;
    if (people != null && people.hasTyped) {
      people.commit();
      return;
    }
    if (!_canSave || _saving) return;
    _saving = true;
    var ok = false;
    try {
      ok = await _write();
    } finally {
      _saving = false;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      AppSnackBar.show(context, 'Could not save this split. Please try again.');
    }
  }

  Future<bool> _write() async {
    final store = widget.store;
    final title = _title.text.trim();
    if (_youPaid) {
      final account = store.startingPayment('expense');
      return store.addSplitBill(
        id: _id,
        amount: _total!,
        categoryId: _category!.id,
        date: _date,
        note: title,
        mode: modeForAccountType(account.type),
        accountId: account.id,
        parts: _people.parts(_shares),
      );
    }
    final what = title.isNotEmpty ? title : _category?.name;
    await store.addBorrow(
      person: _members.firstWhere((m) => m.id == _payerId).name,
      amount: _shares[kYouMemberId]!,
      date: _date,
      note: what == null ? 'Split' : 'Split · $what',
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final store = widget.store;
    final category = _category;
    final problem = _splitProblem;
    return SnackBarInset(
      bottom: PinnedSaveBar.snackInset(context),
      child: Scaffold(
        backgroundColor: colors.background,
        body: FormScaffold(
          title: 'Split a bill',
          saveLabel: 'Save',
          onSave: _canSave ? _save : null,
          saveCaption: problem == null
              ? null
              : MoneyLabel(
                  problem,
                  key: const Key('split-problem'),
                  style: AppType.caption.copyWith(color: colors.expense),
                ),
          saveHint: _total == null ? null : _missing ?? _result,
          onKeyboardDone: () => _peopleCard.currentState?.commit(),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Spacing.sm),
              AmountField(
                controller: _amount,
                symbol: store.currencySymbol,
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
                      onChanged: (_) => setState(() {}),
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
              const SizedBox(height: AppSpacing.sectionGap),
              const FormSectionTitle('Split with'),
              const SizedBox(height: AppSpacing.headingToCard),
              GroupPeopleCard(
                key: _peopleCard,
                members: _members,
                suggestions: _people.suggestions(store),
                parts: _people.shown(store, _total, _shares),
                onAdd: (name) => setState(() => _people.add(store, name)),
                onRemove: _remove,
              ),
              const SizedBox(height: Spacing.block),
              FormGroupCard(
                children: [
                  FormRow(
                    key: const Key('split-payer'),
                    icon: AppIcons.person,
                    onTap: _pickPayer,
                    child: GroupField(
                      label: 'Paid by',
                      value: _members
                          .firstWhere((m) => m.id == _payerId)
                          .name,
                    ),
                  ),
                  FormRow(
                    key: const Key('split-method'),
                    icon: AppIcons.split,
                    onTap: _pickSplit,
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
              const SizedBox(height: AppSpacing.sectionGap),
            ],
          ),
        ),
      ),
    );
  }
}
