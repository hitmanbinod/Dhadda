import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/form/form.dart';
import '../widgets/popup_menu.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/segmented_tabs.dart';

/// Add / edit a group expense, in the order people think about it: what it
/// was, how much, who paid, then how to split it. Every member is listed with
/// their share; a live line under the list says what is still unassigned.
class SplitBillScreen extends StatefulWidget {
  final ExpenseStore store;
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
  static const _methods = [kSplitEqual, kSplitExact, kSplitPercent];

  late final TextEditingController _amount;
  late final TextEditingController _title;
  String? _groupId;
  String _payerId = kYouMemberId;

  /// Who shares an equal split. Exact and percent splits use the typed values.
  final Set<String> _included = {};
  final Map<String, TextEditingController> _inputs = {};
  String _method = kSplitEqual;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    // Keep the exact stored value: moneyNumber() rounds to whole units.
    _amount = TextEditingController(
      text: editing == null ? '' : editing.total.toString(),
    );
    _title = TextEditingController(text: editing?.title ?? '');
    _groupId =
        widget.groupId ??
        (widget.store.groups.isEmpty ? null : widget.store.groups.first.id);
    _syncGroup(keepIncluded: editing != null);
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Group? get _group {
    for (final g in widget.store.groups) {
      if (g.id == _groupId) return g;
    }
    return null;
  }

  TextEditingController _input(String memberId) => _inputs.putIfAbsent(
    '$_method:$memberId',
    () => TextEditingController(),
  );

  double _typed(String memberId) =>
      double.tryParse(_input(memberId).text.replaceAll(',', '')) ?? 0.0;

  void _syncGroup({bool keepIncluded = false}) {
    final group = _group;
    if (group == null) {
      _included.clear();
      return;
    }
    final editing = widget.editing;
    final ids = group.members.map((m) => m.id).toSet();
    if (keepIncluded && editing != null) {
      _included
        ..clear()
        ..addAll(editing.shares.map((s) => s.memberId).where(ids.contains));
      _payerId = ids.contains(editing.paidByMemberId)
          ? editing.paidByMemberId
          : kYouMemberId;
      _method = _methods.contains(editing.splitMethod)
          ? editing.splitMethod
          : kSplitEqual;
      for (final share in editing.shares) {
        if (editing.splitMethod == kSplitExact) {
          _input(share.memberId).text = share.amount.toString();
        } else if (editing.splitMethod == kSplitPercent && editing.total > 0) {
          _input(share.memberId).text =
              (share.amount * 100 / editing.total).toString();
        }
      }
    } else {
      _included
        ..clear()
        ..addAll(ids);
      if (!ids.contains(_payerId)) _payerId = kYouMemberId;
    }
  }

  double? get _total => parseAmount(_amount.text);

  List<GroupMember> get _members => _group?.members ?? const <GroupMember>[];

  /// Each member's share. Exact and percent include whoever has a value.
  Map<String, double> get _shares {
    if (_group == null) return {};
    final total = _total ?? 0;
    switch (_method) {
      case kSplitExact:
        return {
          for (final m in _members)
            if (_typed(m.id) > 0) m.id: _typed(m.id),
        };
      case kSplitPercent:
        return {
          for (final m in _members)
            if (_typed(m.id) > 0) m.id: total * _typed(m.id) / 100,
        };
      default:
        return splitEqually(total, _included.toList(), _payerId);
    }
  }

  double get _percentSum =>
      _members.fold<double>(0.0, (a, m) => a + _typed(m.id));

  String? get _problem {
    if (_group == null) return 'Create a group first';
    final total = _total;
    if (total == null) return 'Enter an amount above 0';
    switch (_method) {
      case kSplitExact:
        final sum = _shares.values.fold<double>(0.0, (a, b) => a + b);
        final left = total - sum;
        if (left.abs() > kGroupEpsilon) {
          return left > 0
              ? '${money(left)} still unassigned'
              : '${money(-left)} more than the total';
        }
      case kSplitPercent:
        if ((_percentSum - 100).abs() > kGroupEpsilon) {
          return 'Percentages must add up to 100';
        }
      default:
        if (_included.isEmpty) return 'Choose at least one member';
    }
    return null;
  }

  Future<void> _save() async {
    if (_problem != null) return;
    final group = _group!;
    final editing = widget.editing;
    final shares = [
      for (final entry in _shares.entries)
        GroupShare(
          id:
              editing?.shares
                  .firstWhere(
                    (s) => s.memberId == entry.key,
                    orElse: () =>
                        const GroupShare(id: '', memberId: '', amount: 0),
                  )
                  .id ??
              '',
          memberId: entry.key,
          amount: entry.value,
        ),
    ];
    if (editing != null) {
      await widget.store.updateGroupExpense(
        group.id,
        editing.copyWith(
          title: _title.text,
          total: _total!,
          paidByMemberId: _payerId,
          splitMethod: _method,
          shares: shares,
        ),
      );
    } else {
      await widget.store.addGroupExpense(
        groupId: group.id,
        title: _title.text,
        total: _total!,
        paidByMemberId: _payerId,
        splitMethod: _method,
        shares: shares,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickGroup() async {
    final items = [
      for (final g in widget.store.groups)
        PopupItem(
          itemKey: Key('split-group-${g.id}'),
          icon: AppIcons.group,
          label: g.name,
          selected: g.id == _groupId,
          onTap: () => Navigator.of(context).pop(g.id),
        ),
    ];
    final picked = await showPopupChoice<String>(
      context: context,
      items: items,
    );
    if (picked != null && mounted) {
      setState(() {
        _groupId = picked;
        _payerId = kYouMemberId;
        _syncGroup();
      });
    }
  }

  Future<void> _pickPayer() async {
    final group = _group;
    if (group == null) return;
    final items = [
      for (final m in group.members)
        PopupItem(
          itemKey: Key('split-payer-${m.id}'),
          icon: AppIcons.person,
          label: m.name,
          selected: m.id == _payerId,
          onTap: () => Navigator.of(context).pop(m.id),
        ),
    ];
    final picked = await showPopupChoice<String>(
      context: context,
      items: items,
    );
    if (picked != null && mounted) setState(() => _payerId = picked);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final group = _group;
    final payer = group?.memberName(_payerId) ?? kYouMemberName;
    final problem = _problem;
    final shares = _shares;

    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: widget.editing == null ? 'Add expense' : 'Edit expense',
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
            FormGroupCard(
              children: [
                FormRow(
                  icon: AppIcons.receipt,
                  child: TextField(
                    key: const Key('split-title'),
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    cursorColor: colors.accent,
                    style: AppType.body.copyWith(color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Description',
                      hintStyle: AppType.body.copyWith(
                        color: colors.textSecondary,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.block),
            AmountField(
              controller: _amount,
              symbol: widget.store.currencySymbol,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Spacing.block),
            FormGroupCard(
              children: [
                if (widget.groupId == null)
                  FormRow(
                    icon: AppIcons.group,
                    onTap: widget.store.groups.length > 1 ? _pickGroup : null,
                    child: _labelled(
                      colors,
                      'Group',
                      group?.name ?? 'No group',
                      chevron: widget.store.groups.length > 1,
                    ),
                  ),
                FormRow(
                  icon: AppIcons.person,
                  onTap: group == null ? null : _pickPayer,
                  child: _labelled(colors, 'Paid by', payer, chevron: true),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            Text(
              'Split',
              style: AppType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: Spacing.md),
            SegmentedTabs(
              labels: const ['Equally', 'Exact', 'Percent'],
              selectedIndex: _methods.indexOf(_method),
              onChanged: (i) => setState(() => _method = _methods[i]),
            ),
            if (group != null) ...[
              const SizedBox(height: Spacing.block),
              AppCard.group(
                dividerIndent: Spacing.lg,
                children: [
                  for (final member in group.members)
                    _memberRow(member, shares[member.id], colors),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              _summary(colors, shares),
            ],
            const SizedBox(height: AppSpacing.sectionGap),
          ],
        ),
      ),
    );
  }

  /// "Label ............ Value ⌄": the label says what the value means.
  Widget _labelled(
    AppColors colors,
    String label,
    String value, {
    bool chevron = false,
  }) {
    return Row(
      children: [
        Text(
          label,
          style: AppType.body.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: AppType.body.copyWith(
              fontWeight: FontWeight.w500,
              color: colors.textPrimary,
            ),
          ),
        ),
        if (chevron) ...[
          const SizedBox(width: Spacing.xs),
          Icon(
            AppIcons.chevronDown,
            size: 20,
            color: colors.textSecondary,
          ),
        ],
      ],
    );
  }

  Widget _memberRow(GroupMember member, double? share, AppColors colors) {
    final avatar = ProfileAvatar(
      name: member.name,
      size: DesignTokens.lentAvatar,
      style: 'initial',
      showRing: false,
    );
    final name = Text(
      member.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.body.copyWith(color: colors.textPrimary),
    );
    final amountStyle = AppType.body.copyWith(
      fontFeatures: AppType.tabular,
      color: colors.textPrimary,
    );

    if (_method == kSplitEqual) {
      final included = _included.contains(member.id);
      return InkWell(
        key: Key('split-member-${member.id}'),
        onTap: () {
          Haptics.selection();
          setState(() {
            if (!_included.remove(member.id)) _included.add(member.id);
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.md,
          ),
          child: Row(
            children: [
              _check(included, colors),
              const SizedBox(width: Spacing.md),
              avatar,
              const SizedBox(width: Spacing.md),
              Expanded(child: name),
              const SizedBox(width: Spacing.sm),
              Text(
                included && share != null ? money(share) : '—',
                style: amountStyle.copyWith(
                  color: included ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final percent = _method == kSplitPercent;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.md,
      ),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                name,
                if (percent && share != null && share > 0)
                  Text(
                    money(share),
                    style: AppType.caption.copyWith(
                      fontFeatures: AppType.tabular,
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.sm),
          _valueField(member.id, percent, colors),
        ],
      ),
    );
  }

  /// A filled field with its unit, so it reads as something to type into.
  Widget _valueField(String memberId, bool percent, AppColors colors) {
    final unitStyle = AppType.body.copyWith(color: colors.textSecondary);
    return Container(
      width: 120,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      decoration: BoxDecoration(
        color: colors.field,
        borderRadius: Radii.fieldRadius,
      ),
      child: Row(
        children: [
          if (!percent) ...[
            Text(widget.store.currencySymbol, style: unitStyle),
            const SizedBox(width: Spacing.xs),
          ],
          Expanded(
            child: TextField(
              key: Key('split-share-$memberId'),
              controller: _input(memberId),
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: (_) => setState(() {}),
              cursorColor: colors.accent,
              style: AppType.body.copyWith(
                color: colors.textPrimary,
                fontFeatures: AppType.tabular,
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '0',
                hintStyle: unitStyle,
              ),
            ),
          ),
          if (percent) ...[
            const SizedBox(width: Spacing.xs),
            Text('%', style: unitStyle),
          ],
        ],
      ),
    );
  }

  Widget _check(bool on, AppColors colors) {
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? colors.accent : Colors.transparent,
        border: Border.all(
          color: on ? colors.accent : colors.textSecondary,
          width: 1.5,
        ),
      ),
      child: on
          ? Icon(AppIcons.check, size: 16, color: colors.onAccent)
          : null,
    );
  }

  /// One live line: what each person pays, or how much is still to assign.
  Widget _summary(AppColors colors, Map<String, double> shares) {
    final total = _total;
    if (total == null) return const SizedBox.shrink();
    String text;
    Color tone = colors.textSecondary;
    switch (_method) {
      case kSplitExact:
        final sum = shares.values.fold<double>(0.0, (a, b) => a + b);
        final left = total - sum;
        final done = left.abs() <= kGroupEpsilon;
        tone = done ? colors.income : colors.expense;
        text =
            '${money(sum)} of ${money(total)} · '
            '${done ? 'all assigned' : left > 0 ? '${money(left)} left' : '${money(-left)} over'}';
      case kSplitPercent:
        final sum = _percentSum;
        final left = 100 - sum;
        final done = left.abs() <= kGroupEpsilon;
        tone = done ? colors.income : colors.expense;
        String pct(double v) =>
            v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
        text =
            '${pct(sum)}% of 100% · '
            '${done ? 'all assigned' : left > 0 ? '${pct(left)}% left' : '${pct(-left)}% over'}';
      default:
        final n = _included.length;
        if (n == 0) return const SizedBox.shrink();
        text = '${money(total / n)} each · $n ${n == 1 ? 'person' : 'people'}';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
      child: Text(
        text,
        key: const Key('split-summary'),
        style: AppType.caption.copyWith(color: tone),
      ),
    );
  }
}
