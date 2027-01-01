import 'package:flutter/material.dart';

import '../format.dart';
import '../group_split.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'form/form.dart';
import 'group_people.dart';
import 'group_split_sheet.dart';
import 'group_widgets.dart';
import 'money_label.dart';

/// Names offered as chips: people already in Ledger loans, then bill-group
/// members (never "You"), newest first, each name once.
List<String> splitNameChoices(ExpenseStore store) {
  final seen = <String>{};
  final out = <String>[];
  void add(String raw) {
    final name = raw.trim();
    if (name.isEmpty || !seen.add(name.toLowerCase())) return;
    out.add(name);
  }

  for (final l in store.loans.reversed) {
    add(l.person);
  }
  for (final g in store.groups) {
    for (final m in g.members) {
      if (m.id != kYouMemberId) add(m.name);
    }
  }
  return out;
}

/// The people sharing one bill outside a group: You, then whoever is added.
/// Their ids only live as long as the form.
class BillPeople {
  BillPeople([Iterable<Loan> split = const []]) {
    for (final l in split) {
      members.add(GroupMember(id: l.id, name: l.person));
    }
  }

  final List<GroupMember> members = [
    const GroupMember(id: kYouMemberId, name: kYouMemberName),
  ];
  int _next = 0;

  /// Someone Dhadda already knows keeps the spelling they have.
  void add(ExpenseStore store, String name) {
    final key = name.trim().toLowerCase();
    final known = splitNameChoices(store).where((n) => n.toLowerCase() == key);
    members.add(
      GroupMember(id: 'new-${_next++}', name: known.firstOrNull ?? name.trim()),
    );
  }

  void remove(GroupMember member) =>
      members.removeWhere((m) => m.id == member.id);

  List<String> suggestions(ExpenseStore store) => splitNameChoices(
    store,
  ).where((n) => groupMemberNamed(members, n) == null).take(8).toList();

  /// What each other person owes; nobody with nothing to pay.
  List<SplitPart> parts(Map<String, double> shares) => [
    for (final m in members)
      if (m.id != kYouMemberId && (shares[m.id] ?? 0) > 0)
        SplitPart(m.name, shares[m.id]!),
  ];

  /// Each person's part as their row shows it. Empty until there is an amount
  /// and someone to split it with.
  Map<String, String> shown(
    ExpenseStore store,
    double? total,
    Map<String, double> shares,
  ) => total == null || members.length < 2
      ? const {}
      : {for (final m in members) m.id: store.showMoney(shares[m.id] ?? 0)};
}

/// Opens the Split sheet for an expense. [existing] prefills it when editing a
/// split. Resolves with one part per person, or null when cancelled.
Future<List<SplitPart>?> showSplitSheet(
  BuildContext context,
  ExpenseStore store,
  Txn txn, {
  List<Loan> existing = const [],
}) {
  return showModalBottomSheet<List<SplitPart>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => SplitSheet(store: store, txn: txn, existing: existing),
  );
}

/// "Split रू 900": who shared an expense you paid, and each one's part. Every
/// other person becomes a lent-out loan.
class SplitSheet extends StatefulWidget {
  const SplitSheet({
    super.key,
    required this.store,
    required this.txn,
    this.existing = const [],
  });

  final ExpenseStore store;
  final Txn txn;

  /// The loans of the split being edited (empty for a new split).
  final List<Loan> existing;

  @override
  State<SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<SplitSheet> {
  final _peopleCard = GlobalKey<GroupPeopleCardState>();
  late final _people = BillPeople(widget.existing);
  late GroupSplit _split = _initialSplit();

  double get _total => widget.txn.amount;

  /// Equal when the saved parts are; otherwise their amounts, with your own
  /// left blank so it stays what is left over.
  GroupSplit _initialSplit() {
    const equal = GroupSplit();
    final shares = equal.shares(_total, _people.members, kYouMemberId);
    return widget.existing.every((l) => sameMoney(l.lent, shares[l.id] ?? 0))
        ? equal
        : GroupSplit(
            method: kSplitExact,
            amounts: {for (final l in widget.existing) l.id: l.lent},
          );
  }

  Map<String, double> get _shares =>
      _split.shares(_total, _people.members, kYouMemberId);

  String? get _problem =>
      _split.problem(_total, _people.members, widget.store.showMoney);

  /// Taking everyone out of a saved split undoes it.
  bool get _canSave =>
      _problem == null &&
      (_people.parts(_shares).isNotEmpty || widget.existing.isNotEmpty);

  Future<void> _pickSplit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showGroupSplitSheet(
      context,
      store: widget.store,
      members: _people.members,
      payerId: kYouMemberId,
      total: _total,
      split: _split,
    );
    if (picked != null && mounted) setState(() => _split = picked);
  }

  void _save() {
    // A name still in the box changes the parts: show them before saving.
    final people = _peopleCard.currentState;
    if (people != null && people.hasTyped) {
      people.commit();
      return;
    }
    if (!_canSave) return;
    Navigator.of(context).pop(_people.parts(_shares));
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final problem = _problem;
    final note = widget.txn.note.trim();
    return FormSheetShell(
      title: 'Split ${store.showMoney(_total)}',
      subtitle: note.isEmpty
          ? store.categoryOf(widget.txn.categoryId).name
          : note,
      footer: FormSheetFooter(
        cta: 'Save',
        enabled: _canSave,
        onSave: _save,
        saveKey: const Key('split-cta'),
      ),
      children: [
        GroupPeopleCard(
          key: _peopleCard,
          members: _people.members,
          suggestions: _people.suggestions(store),
          parts: _people.shown(store, _total, _shares),
          onAdd: (name) => setState(() => _people.add(store, name)),
          onRemove: (member) => setState(() => _people.remove(member)),
        ),
        const SizedBox(height: Spacing.md),
        FormGroupCard(
          children: [
            FormRow(
              key: const Key('split-method'),
              icon: AppIcons.split,
              onTap: _pickSplit,
              child: GroupField(
                label: 'Split',
                value: _split.label(_total, _people.members, kYouMemberId),
              ),
            ),
          ],
        ),
        if (problem != null) ...[
          const SizedBox(height: Spacing.sm),
          MoneyLabel(
            problem,
            key: const Key('split-problem'),
            style: AppType.caption.copyWith(
              color: AppColors.of(context).expense,
            ),
          ),
        ],
      ],
    );
  }
}
