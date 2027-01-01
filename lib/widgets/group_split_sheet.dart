import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../group_split.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'check_circle.dart';
import 'form/form.dart';
import 'group_widgets.dart';
import 'money_label.dart';
import 'profile_avatar.dart';

/// Opens the split sheet of a group expense. Resolves with the new split, or
/// null when it was cancelled.
Future<GroupSplit?> showGroupSplitSheet(
  BuildContext context, {
  required ExpenseStore store,
  required List<GroupMember> members,
  required String payerId,
  required double? total,
  required GroupSplit split,
}) => showModalBottomSheet<GroupSplit>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.of(context).surface2,
  barrierColor: SheetStyle.scrimOf(context),
  shape: SheetStyle.shape(context),
  builder: (_) => GroupSplitSheet(
    store: store,
    members: members,
    payerId: payerId,
    total: total,
    split: split,
  ),
);

/// "Split रू 3,600": who shares the bill and how much each one pays. Every
/// member is listed with their share; one line below says how it works out or
/// what is still missing.
class GroupSplitSheet extends StatefulWidget {
  const GroupSplitSheet({
    super.key,
    required this.store,
    required this.members,
    required this.payerId,
    required this.total,
    required this.split,
  });

  final ExpenseStore store;
  final List<GroupMember> members;
  final String payerId;

  /// Null while the form has no amount yet.
  final double? total;
  final GroupSplit split;

  @override
  State<GroupSplitSheet> createState() => _GroupSplitSheetState();
}

class _GroupSplitSheetState extends State<GroupSplitSheet> {
  static const _methods = [
    kSplitEqual,
    kSplitExact,
    kSplitPercent,
    kSplitShares,
  ];

  late String _method = widget.split.method;
  late final Set<String> _leftOut = {...widget.split.leftOut};
  late final Map<String, int> _weights = {...widget.split.weights};
  late final Map<String, TextEditingController> _amounts = {
    for (final m in widget.members)
      m.id: TextEditingController(
        text: switch (widget.split.amounts[m.id]) {
          null => '',
          0 => '0',
          final v => amountInputText(v),
        },
      ),
  };
  late final Map<String, TextEditingController> _percents = {
    for (final m in widget.members)
      m.id: TextEditingController(
        text: switch (widget.split.percents[m.id]) {
          null => '',
          final v => _trimmed(v),
        },
      ),
  };

  @override
  void dispose() {
    for (final c in [..._amounts.values, ..._percents.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// 900 rather than 900.0, and no floating-point tail on a percentage.
  static String _trimmed(double v) =>
      v.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');

  /// What was typed; an empty box is not in the result.
  static Map<String, double> _read(Map<String, TextEditingController> boxes) =>
      {
        for (final e in boxes.entries)
          e.key: ?double.tryParse(e.value.text.replaceAll(',', '').trim()),
      };

  GroupSplit get _split => GroupSplit(
    method: _method,
    leftOut: {..._leftOut},
    amounts: _read(_amounts),
    percents: _read(_percents),
    weights: {..._weights},
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final store = widget.store;
    final total = widget.total;
    final split = _split;
    final problem = split.problem(total, widget.members, store.showMoney);
    final shares = split.shares(total ?? 0, widget.members, widget.payerId);
    return FormSheetShell(
      title: total == null ? 'Split' : 'Split ${store.showMoney(total)}',
      subtitle: switch (_method) {
        kSplitEqual => 'Tap to leave someone out',
        kSplitShares => 'Give a couple two shares',
        _ => 'Anyone left blank shares the rest equally',
      },
      footer: FormSheetFooter(
        cta: 'Done',
        enabled: problem == null,
        onSave: () => Navigator.of(context).pop(split),
        saveKey: const Key('group-split-done'),
      ),
      children: [
        FormSegmented(
          labels: const ['Equally', 'Amounts', 'Percent', 'Shares'],
          selectedIndex: _methods.indexOf(_method),
          selectedColor: colors.accent,
          onChanged: (i) => setState(() => _method = _methods[i]),
        ),
        const SizedBox(height: Spacing.sm),
        for (final m in widget.members) _row(m, shares[m.id] ?? 0, colors),
        const SizedBox(height: Spacing.xs),
        Semantics(
          liveRegion: true,
          child: MoneyLabel(
            problem ?? split.summary(total, widget.members, store.showMoney),
            key: const Key('split-summary'),
            style: AppType.caption.copyWith(
              color: problem == null ? colors.textSecondary : colors.expense,
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(GroupMember member, double share, AppColors colors) {
    final store = widget.store;
    final shown = widget.total != null && share > 0
        ? store.showMoney(share)
        : null;
    final avatar = ProfileAvatar(
      name: member.name,
      size: DesignTokens.lentAvatar,
      style: 'initial',
      showRing: false,
    );
    switch (_method) {
      case kSplitEqual:
        final included = !_leftOut.contains(member.id);
        return GroupRow(
          key: Key('split-member-${member.id}'),
          inset: GroupRow.sheetInset,
          onTap: () {
            Haptics.selection();
            setState(() {
              if (!_leftOut.remove(member.id)) _leftOut.add(member.id);
            });
          },
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CheckCircle(checked: included),
              const SizedBox(width: Spacing.md),
              avatar,
            ],
          ),
          title: member.name,
          trailing: GroupRowAmount(
            amount: shown ?? (included ? '' : '—'),
            tone: included ? colors.textPrimary : colors.textSecondary,
          ),
        );
      case kSplitShares:
        final count = _split.weightOf(member.id);
        return GroupRow(
          inset: GroupRow.sheetInset,
          mergeSemantics: false,
          leading: avatar,
          title: member.name,
          subtitle: shown,
          trailing: _stepper(member, count, colors),
        );
      default:
        final percent = _method == kSplitPercent;
        return GroupRow(
          inset: GroupRow.sheetInset,
          mergeSemantics: false,
          leading: avatar,
          title: member.name,
          subtitle: percent ? shown : null,
          trailing: _box(member, share, percent, colors),
        );
    }
  }

  void _setWeight(GroupMember member, int count) {
    Haptics.selection();
    setState(() => _weights[member.id] = count);
  }

  Widget _stepper(GroupMember member, int count, AppColors colors) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        key: Key('split-minus-${member.id}'),
        tooltip: 'Fewer shares for ${member.name}',
        onPressed: count == 0 ? null : () => _setWeight(member, count - 1),
        icon: const Icon(AppIcons.minus),
        color: colors.accent,
      ),
      SizedBox(
        width: 28,
        child: Text(
          '$count',
          key: Key('split-count-${member.id}'),
          textAlign: TextAlign.center,
          style: AppType.body.copyWith(
            fontFeatures: AppType.tabular,
            color: colors.textPrimary,
          ),
        ),
      ),
      IconButton(
        key: Key('split-plus-${member.id}'),
        tooltip: 'More shares for ${member.name}',
        onPressed: count >= 99 ? null : () => _setWeight(member, count + 1),
        icon: const Icon(AppIcons.add),
        color: colors.accent,
      ),
    ],
  );

  /// A filled box with its unit. Left blank, it shows in quiet ink what this
  /// person ends up with.
  Widget _box(
    GroupMember member,
    double share,
    bool percent,
    AppColors colors,
  ) {
    final boxes = percent ? _percents : _amounts;
    final controller = boxes[member.id]!;
    final blank = controller.text.trim().isEmpty;
    final quiet = AppType.body.copyWith(color: colors.textSecondary);
    final hint = percent
        ? _blankPercent
        : share <= 0
        ? '0'
        : widget.store.hideBalance
        ? '•••'
        : moneyNumber(share);
    return Container(
      // The metrics of the form sheets' filled fields, at the 48dp target.
      width: 132,
      height: Sizes.minTap,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      decoration: BoxDecoration(
        color: colors.field,
        borderRadius: AppShape.of(context).cornerRadius(formFieldRadius),
      ),
      child: Row(
        children: [
          if (!percent) ...[
            // The symbol is the number's own colour and size.
            Text(
              widget.store.currencySymbol,
              style: blank
                  ? quiet
                  : AppType.body.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(width: Spacing.xs),
          ],
          Expanded(
            child: Semantics(
              label: percent
                  ? 'Percent for ${member.name}'
                  : 'Amount for ${member.name}',
              child: TextField(
                key: Key('split-share-${member.id}'),
                controller: controller,
                // Money starts from the left after its symbol; a percentage
                // keeps its number against the % sign at the right.
                textAlign: percent ? TextAlign.right : TextAlign.left,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                // Money follows the shared amount rule (two decimals); a
                // percentage may need more, so it keeps a plain number filter.
                inputFormatters: percent
                    ? [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))]
                    : const [AmountInputFormatter()],
                onChanged: (_) => setState(() {}),
                cursorColor: colors.accent,
                style: AppType.body.copyWith(
                  color: colors.textPrimary,
                  fontFeatures: AppType.tabular,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: quiet.copyWith(fontFeatures: AppType.tabular),
                ),
              ),
            ),
          ),
          if (percent) ...[
            const SizedBox(width: Spacing.xs),
            Text('%', style: quiet),
          ],
        ],
      ),
    );
  }

  /// What each blank percentage box stands for.
  String get _blankPercent {
    final typed = _read(_percents);
    final blank = widget.members.length - typed.length;
    final left = 100 - typed.values.fold<double>(0, (a, v) => a + v);
    return blank == 0 || left <= 0 ? '0' : moneyNumber(left / blank);
  }
}
