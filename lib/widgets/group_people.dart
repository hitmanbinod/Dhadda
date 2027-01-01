// Who shares a cost: the one list New group, the group page and both ways to
// split a bill share, and the sheets to rename and remove people of a group.
import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_filter_chip.dart';
import 'app_icon.dart';
import 'delete.dart';
import 'form/form.dart';
import 'form/tap_to_type.dart';
import 'group_widgets.dart';
import 'profile_avatar.dart';
import 'tonal_pill_button.dart';

/// The person in [members] who already has [name], whatever its capitals.
GroupMember? groupMemberNamed(Iterable<GroupMember> members, String name) {
  final key = name.trim().toLowerCase();
  for (final m in members) {
    if (m.name.trim().toLowerCase() == key) return m;
  }
  return null;
}

/// What a name box says about a name that is taken.
String groupNameTaken(GroupMember member) => member.id == kYouMemberId
    ? 'You are already here'
    : '${member.name} is already here';

/// Names from other groups that are not among [members], newest group first.
List<String> groupPeopleSuggestions(
  ExpenseStore store,
  List<GroupMember> members, {
  int limit = 8,
}) {
  final groups = [...store.groups]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final seen = <String>{for (final m in members) m.name.trim().toLowerCase()};
  return [
    for (final g in groups)
      for (final m in g.members)
        if (m.id != kYouMemberId && seen.add(m.name.trim().toLowerCase()))
          m.name,
  ].take(limit).toList();
}

/// Suggested names, a name box, then everyone: newest first, You last.
/// Nothing is kept here but the text being typed.
class GroupPeopleCard extends StatefulWidget {
  const GroupPeopleCard({
    super.key,
    required this.members,
    required this.onAdd,
    this.onTap,
    this.onRemove,
    this.parts = const {},
    this.suggestions = const [],
    this.autofocus = false,
  });

  final List<GroupMember> members;
  final List<String> suggestions;

  /// A name nobody here has yet.
  final ValueChanged<String> onAdd;

  /// Opens a person to edit them. Null where people are only added and removed.
  final ValueChanged<GroupMember>? onTap;

  /// Takes a person off this bill with the cross on their row.
  final ValueChanged<GroupMember>? onRemove;

  /// What each person pays, by member id, already formatted.
  final Map<String, String> parts;
  final bool autofocus;

  @override
  State<GroupPeopleCard> createState() => GroupPeopleCardState();
}

class GroupPeopleCardState extends State<GroupPeopleCard> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  /// Shown under the box until the name changes.
  String? _problem;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get hasTyped => _input.text.trim().isNotEmpty;

  /// Adds the name still in the box, so a form never drops it. False when it
  /// could not be added; the box then says why.
  bool commit() {
    final name = _input.text.trim();
    if (name.isEmpty) return true;
    final taken = groupMemberNamed(widget.members, name);
    if (taken != null) {
      setState(() => _problem = groupNameTaken(taken));
      return false;
    }
    widget.onAdd(name);
    _input.clear();
    setState(() => _problem = null);
    return true;
  }

  void _tap(GroupMember member) {
    // The edit sheet brings its own keyboard.
    _focus.unfocus();
    widget.onTap?.call(member);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.suggestions.isNotEmpty) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final (i, name) in widget.suggestions.indexed) ...[
                  if (i > 0) const SizedBox(width: AppFilterChip.gap),
                  AppFilterChip(
                    key: Key('group-suggestion-$name'),
                    label: name,
                    largeTarget: true,
                    leadingIcon: AppIcons.add,
                    onTap: () => widget.onAdd(name),
                  ),
                ],
              ],
            ),
          ),
          // The chips carry 6dp of tap area below.
          const SizedBox(height: Spacing.md - 6),
        ],
        AppCard.rows(
          children: [
            _nameRow(colors),
            for (final member in widget.members.reversed)
              if (member.id != kYouMemberId) _row(member, colors),
            for (final member in widget.members)
              if (member.id == kYouMemberId) _row(member, colors),
          ],
        ),
      ],
    );
  }

  Widget _nameRow(AppColors colors) {
    final style = AppType.value.copyWith(
      fontWeight: FontWeight.w400,
      color: colors.textPrimary,
    );
    return TapToType(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: GroupRow.minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.cardInset,
            vertical: GroupRow.targetInset,
          ),
          child: Row(
            children: [
              AppIconTile(
                style: AppIconTiles.person,
                tint: colors.accent,
                alwaysFilled: true,
                child: AppIcon(
                  AppIcons.personAdd,
                  size: AppIconSize.tile,
                  color: colors.accent,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('group-member-input'),
                      controller: _input,
                      focusNode: _focus,
                      autofocus: widget.autofocus,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_problem != null) setState(() => _problem = null);
                      },
                      // Keeps the keyboard up for the next name.
                      onEditingComplete: () {},
                      onSubmitted: (_) => commit(),
                      // Two people below the box stay in view while typing.
                      scrollPadding: const EdgeInsets.only(
                        top: Spacing.xl,
                        bottom: GroupRow.minHeight * 2,
                      ),
                      cursorColor: colors.accent,
                      style: style,
                      decoration: InputDecoration(
                        hintText: 'Add a name',
                        hintStyle: style.copyWith(color: colors.textSecondary),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        // A 48dp target for TalkBack. The row is that tall
                        // anyway; with a message below, it is taller.
                        contentPadding: EdgeInsets.symmetric(
                          vertical: _problem == null ? 13 : 0,
                        ),
                      ),
                    ),
                    if (_problem != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _problem!,
                          style: AppType.label.copyWith(color: colors.expense),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Builder(
                builder: (context) => TonalPillButton(
                  key: const Key('group-member-add'),
                  label: 'Add',
                  compact: true,
                  onPressed: () {
                    if (hasTyped) {
                      commit();
                    } else {
                      TapToType.open(context);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(GroupMember member, AppColors colors) {
    final you = member.id == kYouMemberId;
    if (widget.onRemove != null) return _billRow(member, you, colors);
    return GroupRow(
      key: Key('group-person-${member.id}'),
      onTap: you ? null : () => _tap(member),
      leading: ProfileAvatar(
        name: member.name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: member.name,
      trailing: you
          ? null
          : Icon(
              AppIcons.edit,
              size: DesignTokens.formRowIcon,
              color: colors.textSecondary,
              semanticLabel: 'Edit',
            ),
    );
  }

  /// A person on a bill: their part, then the cross that takes them off it.
  Widget _billRow(GroupMember member, bool you, AppColors colors) {
    // The cross stands in its 48dp target; it ends on the card's inset.
    const spare = (Sizes.minTap - DesignTokens.formRowIcon) / 2;
    return GroupRow(
      key: Key('group-person-${member.id}'),
      mergeSemantics: you,
      inset: const EdgeInsets.fromLTRB(
        Spacing.cardInset,
        GroupRow.targetInset,
        Spacing.cardInset - spare,
        GroupRow.targetInset,
      ),
      leading: ProfileAvatar(
        name: member.name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: member.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GroupRowAmount(
            amount: widget.parts[member.id] ?? '',
            tone: colors.textPrimary,
          ),
          if (you)
            const SizedBox(width: Sizes.minTap)
          else
            IconButton(
              key: Key('group-person-remove-${member.name}'),
              tooltip: 'Remove ${member.name}',
              iconSize: DesignTokens.formRowIcon,
              color: colors.textSecondary,
              onPressed: () => widget.onRemove!(member),
              icon: const Icon(AppIcons.close),
            ),
        ],
      ),
    );
  }
}

Future<T?> _showSheet<T>(BuildContext context, Widget sheet) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => sheet,
    );

/// The people of one group: add, rename, remove. Each change is saved at once.
Future<void> showGroupPeopleSheet(
  BuildContext context,
  ExpenseStore store,
  String groupId,
) =>
    _showSheet<void>(context, GroupPeopleSheet(store: store, groupId: groupId));

class GroupPeopleSheet extends StatefulWidget {
  const GroupPeopleSheet({
    super.key,
    required this.store,
    required this.groupId,
  });

  final ExpenseStore store;
  final String groupId;

  @override
  State<GroupPeopleSheet> createState() => _GroupPeopleSheetState();
}

class _GroupPeopleSheetState extends State<GroupPeopleSheet> {
  final _card = GlobalKey<GroupPeopleCardState>();

  Group? get _group =>
      widget.store.groups.where((g) => g.id == widget.groupId).firstOrNull;

  /// With only you in the group, the keyboard is ready for the first name.
  late final bool _first = (_group?.members.length ?? 0) < 2;

  Future<void> _edit(Group group, GroupMember member) async {
    final edit = await showPersonSheet(
      context,
      member,
      members: group.members,
      place: group.name,
      usedIn: !groupMemberInUse(group, member.id)
          ? null
          : group.expenses.any(
              (e) =>
                  e.paidByMemberId == member.id ||
                  e.shares.any((s) => s.memberId == member.id),
            )
          ? 'expenses'
          : 'payments',
    );
    if (edit == null || !mounted) return;
    if (edit.remove) {
      // Asked first: an Undo card would be hidden behind this sheet.
      final ok = await showDeleteConfirm(
        context,
        title: 'Remove person',
        body: '${member.name} has no expenses in ${group.name}.',
        confirmLabel: 'Remove',
        confirmKey: const Key('group-person-remove-confirm'),
      );
      if (!ok) return;
      Haptics.reject();
      await widget.store.removeGroupMember(group.id, member.id);
    } else {
      await widget.store.renameGroupMember(group.id, member.id, edit.name);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final group = _group;
      if (group == null) return const SizedBox.shrink();
      return FormSheetShell(
        title: 'People · ${group.members.length}',
        subtitle: groupIsNew(group)
            ? 'Who shares the costs'
            : 'Someone new joins from the next expense',
        footer: FormSheetFooter(
          cta: 'Done',
          enabled: true,
          showCancel: false,
          saveKey: const Key('group-people-done'),
          onSave: () {
            if (_card.currentState?.commit() ?? true) {
              Navigator.of(context).pop();
            }
          },
        ),
        children: [
          GroupPeopleCard(
            key: _card,
            members: group.members,
            suggestions: groupPeopleSuggestions(widget.store, group.members),
            autofocus: _first,
            onAdd: (name) => widget.store.addGroupMember(group.id, name),
            onTap: (member) => _edit(group, member),
          ),
        ],
      );
    },
  );
}

/// What [showPersonSheet] was closed with.
typedef PersonEdit = ({String name, bool remove});

/// Renames [member], or removes them unless they have something here ([usedIn]:
/// 'expenses' or 'payments'). [place] is the group's name. Null when closed without a change.
Future<PersonEdit?> showPersonSheet(
  BuildContext context,
  GroupMember member, {
  required List<GroupMember> members,
  required String place,
  String? usedIn,
}) => _showSheet<PersonEdit>(
  context,
  PersonSheet(member: member, members: members, place: place, usedIn: usedIn),
);

class PersonSheet extends StatefulWidget {
  const PersonSheet({
    super.key,
    required this.member,
    required this.members,
    required this.place,
    this.usedIn,
  });

  final GroupMember member;
  final List<GroupMember> members;
  final String place;
  final String? usedIn;

  @override
  State<PersonSheet> createState() => _PersonSheetState();
}

class _PersonSheetState extends State<PersonSheet> {
  late final _name = TextEditingController(text: widget.member.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _typed => _name.text.trim();

  /// Someone else here who has the typed name.
  GroupMember? get _taken => groupMemberNamed(
    widget.members.where((m) => m.id != widget.member.id),
    _typed,
  );

  bool get _canSave => _typed.isNotEmpty && _taken == null;

  void _save() {
    if (!_canSave) return;
    Navigator.of(context).pop<PersonEdit>(
      _typed == widget.member.name ? null : (name: _typed, remove: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final taken = _taken;
    final used = widget.usedIn;
    final note = taken != null
        ? groupNameTaken(taken)
        : used != null
        ? 'The new name shows in every expense here.\n'
              '${widget.member.name} has $used here and can’t be removed.'
        : null;
    return FormSheetShell(
      title: 'Edit person',
      subtitle: widget.place,
      deleteKey: const Key('group-person-remove'),
      onDelete: used != null
          ? null
          : () =>
                Navigator.of(context)
                    .pop<PersonEdit>((name: widget.member.name, remove: true)),
      footer: FormSheetFooter(
        cta: 'Save',
        enabled: _canSave,
        onSave: _save,
        saveKey: const Key('group-person-save'),
      ),
      children: [
        FormSheetField(
          label: 'Name',
          controller: _name,
          fieldKey: const Key('group-person-name'),
          textCapitalization: TextCapitalization.words,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        if (note != null) ...[
          const SizedBox(height: Spacing.sm),
          Text(
            note,
            style: AppType.label.copyWith(
              color: taken == null ? colors.textSecondary : colors.expense,
            ),
          ),
        ],
      ],
    );
  }
}
