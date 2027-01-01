import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/choice_grid.dart';
import '../widgets/form/form.dart';
import '../widgets/group_kind_grid.dart';
import '../widgets/group_members_card.dart';
import '../widgets/group_widgets.dart';
import 'group_detail_screen.dart';

/// Create or edit a group: its name, what it is for and, when creating, who is
/// in it. "You" is pre-added by the store and cannot be removed; only this
/// device's names are stored. Nothing changes until Save, people included.
class NewGroupScreen extends StatefulWidget {
  final ExpenseStore store;
  final Group? editing;

  /// Creating for a caller that wants the group: pops with its id instead of
  /// opening it.
  final bool returnId;

  const NewGroupScreen({
    super.key,
    required this.store,
    this.editing,
    this.returnId = false,
  });

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  static const _maxSuggestions = 8;

  late final TextEditingController _name = TextEditingController(
    text: widget.editing?.name ?? '',
  );
  late String _kind = switch (widget.editing) {
    null => widget.store.groupKinds.first.id,
    // No type, or one since deleted, shows as Other.
    final g => widget.store.groupKindOf(g.kind).id,
  };
  final _kindGrid = GlobalKey<ChoiceGridState>();

  /// Sheets stacked over the form hide its pinned Save bar.
  int _sheetDepth = 0;
  final List<String> _extraNames = [];

  /// Members of the edited group taken out, until Save.
  final Set<String> _removed = {};

  /// A member name still sitting in the input.
  String _typed = '';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _creating => widget.editing == null;

  bool get _canSave => _name.text.trim().isNotEmpty;

  bool _isMember(String name) {
    final key = name.toLowerCase();
    return key == kYouMemberName.toLowerCase() ||
        _kept.any((m) => m.name.toLowerCase() == key) ||
        _extraNames.any((n) => n.toLowerCase() == key);
  }

  /// The edited group's people who stay.
  List<GroupMember> get _kept => [
    for (final m in widget.editing?.members ?? const <GroupMember>[])
      if (!_removed.contains(m.id)) m,
  ];

  void _remove(String id) {
    final editing = widget.editing;
    if (editing != null && editing.members.any((m) => m.id == id)) {
      if (groupMemberInUse(editing, id)) {
        AppSnackBar.show(
          context,
          '${editing.memberName(id)} has expenses or payments here.',
        );
        return;
      }
      setState(() => _removed.add(id));
      return;
    }
    setState(() => _extraNames.removeWhere((n) => 'draft-$n' == id));
  }

  void _add(String raw) {
    final name = raw.trim();
    if (name.isEmpty || _isMember(name)) return;
    // Someone just taken out comes back as the same member.
    final back = [
      for (final m in widget.editing?.members ?? const <GroupMember>[])
        if (_removed.contains(m.id) &&
            m.name.toLowerCase() == name.toLowerCase())
          m.id,
    ];
    setState(() {
      if (back.isEmpty) {
        _extraNames.add(name);
      } else {
        _removed.remove(back.first);
      }
    });
  }

  /// Names from other groups that are not in this one yet, newest group first.
  List<String> get _suggestions {
    final groups = [...widget.store.groups]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final seen = <String>{};
    return [
      for (final g in groups)
        for (final m in g.members)
          if (m.id != kYouMemberId &&
              !_isMember(m.name) &&
              seen.add(m.name.toLowerCase()))
            m.name,
    ].take(_maxSuggestions).toList();
  }

  Future<FormSheetValue?> _runSheet(
    Future<FormSheetValue?> Function() open,
  ) async {
    setState(() => _sheetDepth++);
    try {
      return await open();
    } finally {
      if (mounted) setState(() => _sheetDepth--);
    }
  }

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    _saving = true;
    final editing = widget.editing;
    final typed = _typed.trim();
    if (typed.isNotEmpty) _add(typed);
    try {
      if (editing != null) {
        await widget.store.updateGroup(
          editing.id,
          name: _name.text,
          kind: _kind,
        );
        for (final name in _extraNames) {
          await widget.store.addGroupMember(editing.id, name);
        }
        for (final id in _removed) {
          await widget.store.removeGroupMember(editing.id, id);
        }
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final id = await widget.store.addGroup(
        _name.text,
        memberNames: _extraNames,
        kind: _kind,
      );
      if (!mounted) return;
      if (widget.returnId) {
        Navigator.of(context).pop(id);
        return;
      }
      // Straight into the new group, where the first expense gets added.
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => GroupDetailScreen(store: widget.store, groupId: id),
        ),
      );
    } catch (_) {
      // Let the owner try again.
      _saving = false;
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final suggestions = _suggestions;
    final members = [
      if (_creating)
        const GroupMember(id: kYouMemberId, name: kYouMemberName)
      else
        ..._kept,
      for (final name in _extraNames)
        GroupMember(id: 'draft-$name', name: name),
    ];
    return SnackBarInset(
      bottom: PinnedSaveBar.snackInset(context),
      child: Scaffold(
        backgroundColor: colors.background,
        body: FormScaffold(
          title: _creating ? 'New group' : 'Edit group',
          saveLabel: _creating ? 'Create group' : 'Save',
          onSave: _canSave ? _save : null,
          saveBarVisible: _sheetDepth == 0,
          onBack: () {
            if (_kindGrid.currentState?.exitEditing() ?? false) return;
            Navigator.of(context).pop();
          },
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: Spacing.sm),
              _nameCard(colors),
              const SizedBox(height: AppSpacing.sectionGap),
              GroupKindGrid(
                store: widget.store,
                gridKey: _kindGrid,
                selectedId: _kind,
                openOnSelected: !_creating,
                runSheet: _runSheet,
                onSelect: (id) {
                  if (mounted) setState(() => _kind = id);
                },
              ),
              const SizedBox(height: AppSpacing.sectionGap),
              FormSectionTitle('Members · ${members.length}'),
              const SizedBox(height: AppSpacing.headingToCard),
              GroupMembersCard(
                members: members,
                onAdd: _add,
                onTyped: (value) => _typed = value,
                onRemove: _remove,
              ),
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: Spacing.section),
                const FormSectionTitle('Suggestions'),
                // The chips carry 6dp of tap area above and below.
                const SizedBox(height: Spacing.md - 6),
                Wrap(
                  spacing: AppFilterChip.gap,
                  runSpacing: 0,
                  children: [
                    for (final name in suggestions)
                      AppFilterChip(
                        key: Key('new-group-suggestion-$name'),
                        label: name,
                        largeTarget: true,
                        leadingIcon: AppIcons.add,
                        onTap: () => _add(name),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.sectionGap),
            ],
          ),
        ),
      ),
    );
  }

  /// The chosen type's tile beside the name, as it will appear in the list.
  Widget _nameCard(AppColors colors) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      child: SizedBox(
        height: DesignTokens.formRowHeight + Spacing.sm,
        child: Row(
          children: [
            ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) =>
                  GroupKindTile(kind: widget.store.groupKindOf(_kind)),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: GroupTextField(
                key: const Key('new-group-name'),
                controller: _name,
                hint: 'Group name',
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
