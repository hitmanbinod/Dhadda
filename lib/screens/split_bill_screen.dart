import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../store.dart';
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

/// Split-a-bill form. Shared by the Groups card-button, the group detail +
/// button and editing an existing group expense.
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
  final Set<String> _included = {};
  final Map<String, TextEditingController> _inputs = {};
  String _method = kSplitEqual;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _amount = TextEditingController(
      text: editing == null ? '' : moneyNumber(editing.total),
    );
    _title = TextEditingController(text: editing?.title ?? '');
    _groupId = widget.groupId ?? (widget.store.groups.isEmpty ? null : widget.store.groups.first.id);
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
          _input(share.memberId).text = moneyNumber(share.amount);
        } else if (editing.splitMethod == kSplitPercent && editing.total > 0) {
          _input(share.memberId).text =
              moneyNumber(share.amount * 100 / editing.total);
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

  Map<String, double> get _shares {
    final group = _group;
    if (group == null) return {};
    final ids = _included.toList();
    switch (_method) {
      case kSplitExact:
        return {
          for (final id in ids)
            id: double.tryParse(_input(id).text.replaceAll(',', '')) ?? 0.0,
        };
      case kSplitPercent:
        final total = _total ?? 0;
        return {
          for (final id in ids)
            id: total * (double.tryParse(_input(id).text.replaceAll(',', '')) ?? 0.0) / 100,
        };
      default:
        return splitEqually(_total ?? 0, ids, _payerId);
    }
  }

  String? get _problem {
    if (_group == null) return 'Create a group first';
    final total = _total;
    if (total == null) return 'Enter an amount above 0';
    if (_included.isEmpty) return 'Choose at least one member';
    if (_method == kSplitExact) {
      final sum = _shares.values.fold<double>(0.0, (a, b) => a + b);
      final left = total - sum;
      if (left.abs() > kGroupEpsilon) return '${money(left)} still unassigned';
    }
    if (_method == kSplitPercent) {
      final sum = _inputs.entries
          .where((e) => e.key.startsWith('$_method:'))
          .fold<double>(
            0.0,
            (a, e) =>
                a + (double.tryParse(e.value.text.replaceAll(',', '')) ?? 0.0),
          );
      if ((sum - 100).abs() > kGroupEpsilon) {
        return 'Percentages must add up to 100';
      }
    }
    return null;
  }

  Future<void> _save() async {
    if (_problem != null) return;
    final group = _group!;
    final shares = [
      for (final entry in _shares.entries)
        GroupShare(id: widget.editing?.shares.firstWhere(
              (s) => s.memberId == entry.key,
              orElse: () => const GroupShare(id: '', memberId: '', amount: 0),
            ).id ?? '',
          memberId: entry.key,
          amount: entry.value),
    ];
    final editing = widget.editing;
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
          icon: Icons.groups_outlined,
          label: g.name,
          selected: g.id == _groupId,
          onTap: () => Navigator.of(context).pop(g.id),
        ),
    ];
    final picked = await showPopupChoice<String>(context: context, items: items);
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
          icon: Icons.person_outline,
          label: m.name,
          selected: m.id == _payerId,
          onTap: () => Navigator.of(context).pop(m.id),
        ),
    ];
    final picked = await showPopupChoice<String>(context: context, items: items);
    if (picked != null && mounted) setState(() => _payerId = picked);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final group = _group;
    final caption = group == null ? 'No group' : group.name;
    final payer = group?.memberName(_payerId) ?? kYouMemberName;
    final problem = _problem;
    final shares = _shares;

    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: widget.editing == null ? 'Split a bill' : 'Edit expense',
        saveLabel: 'Save split',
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
            AmountField(
              controller: _amount,
              symbol: widget.store.currencySymbol,
              alignLeft: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Spacing.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
              child: Text(
                '${_title.text.trim()} · $caption · Paid by $payer',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.caption.copyWith(color: colors.textSecondary),
              ),
            ),
            const SizedBox(height: Spacing.xl),
            FormGroupCard(
              children: [
                FormRow(
                  icon: Icons.edit_outlined,
                  child: TextField(
                    key: const Key('split-title'),
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                    cursorColor: colors.accent,
                    style: AppType.body.copyWith(color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'What was it for',
                      hintStyle:
                          AppType.body.copyWith(color: colors.textSecondary),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                FormRow(
                  icon: Icons.groups_outlined,
                  onTap: _pickGroup,
                  child: Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(color: colors.textPrimary),
                  ),
                ),
                FormRow(
                  icon: Icons.person_outline,
                  onTap: _pickPayer,
                  child: Text(
                    payer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(color: colors.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.xl),
            Text(
              'Split between',
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: Spacing.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final member in group?.members ?? const <GroupMember>[])
                    _memberChip(member, colors),
                ],
              ),
            ),
            const SizedBox(height: Spacing.xl),
            SegmentedTabs(
              labels: const ['Equal', 'Exact', 'Percent'],
              selectedIndex: _methods.indexOf(_method),
              onChanged: (i) {
                Haptics.selection();
                setState(() => _method = _methods[i]);
              },
            ),
            const SizedBox(height: Spacing.md),
            AppCard.group(
              dividerIndent: Spacing.lg,
              children: [
                for (final member in group?.members ?? const <GroupMember>[])
                  if (_included.contains(member.id))
                    _shareRow(member, shares[member.id] ?? 0, colors),
              ],
            ),
            const SizedBox(height: Spacing.xl),
          ],
        ),
      ),
    );
  }

  Widget _memberChip(GroupMember member, AppColors colors) {
    final included = _included.contains(member.id);
    return Padding(
      padding: const EdgeInsets.only(right: Spacing.md),
      child: InkWell(
        key: Key('split-member-${member.id}'),
        onTap: () {
          Haptics.selection();
          setState(() {
            if (included) {
              _included.remove(member.id);
            } else {
              _included.add(member.id);
            }
          });
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: included
                    ? Border.all(color: colors.accent, width: 2)
                    : null,
              ),
              child: ProfileAvatar(
                name: member.name,
                size: DesignTokens.lentAvatar,
                style: 'initial',
                showRing: false,
              ),
            ),
            const SizedBox(height: Spacing.xs),
            Text(
              member.name,
              maxLines: 1,
              style: AppType.caption.copyWith(
                color: included ? colors.accent : colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shareRow(GroupMember member, double share, AppColors colors) {
    final editable = _method != kSplitEqual;
    final controller = _input(member.id);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.sm,
      ),
      child: Row(
        children: [
          ProfileAvatar(
            name: member.name,
            size: DesignTokens.lentAvatar,
            style: 'initial',
            showRing: false,
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              member.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(color: colors.textPrimary),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          SizedBox(
            width: 96,
            child: editable
                ? TextField(
                    key: Key('split-share-${member.id}'),
                    controller: controller,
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
                    ),
                  )
                : Text(
                    money(share),
                    textAlign: TextAlign.right,
                    style: AppType.body.copyWith(
                      color: colors.textPrimary,
                      fontFeatures: AppType.tabular,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
