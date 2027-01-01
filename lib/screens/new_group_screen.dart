import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/choice_grid.dart';
import '../widgets/form/form.dart';
import '../widgets/form/tap_to_type.dart';
import '../widgets/group_kind_grid.dart';
import '../widgets/group_people.dart';
import '../widgets/group_widgets.dart';
import 'group_detail_screen.dart';

/// Create or edit a group: its name, what it is for and, when creating, who is
/// in it. "You" is pre-added by the store and cannot be removed; only this
/// device's names are stored. An existing group's people are changed from its
/// page (`showGroupPeopleSheet`).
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

  /// Who will be in the new group. Saved with it; the ids are only for here.
  final List<GroupMember> _people = [
    const GroupMember(id: kYouMemberId, name: kYouMemberName),
  ];
  final _peopleCard = GlobalKey<GroupPeopleCardState>();
  int _nextPerson = 0;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _creating => widget.editing == null;

  bool get _canSave => _name.text.trim().isNotEmpty;

  void _addPerson(String name) => setState(
    () => _people.add(GroupMember(id: 'new-${_nextPerson++}', name: name)),
  );

  Future<void> _editPerson(GroupMember member) async {
    setState(() => _sheetDepth++);
    final edit = await showPersonSheet(
      context,
      member,
      members: _people,
      place: _name.text.trim().isEmpty ? 'New group' : _name.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _sheetDepth--;
      if (edit == null) return;
      final at = _people.indexWhere((m) => m.id == member.id);
      if (at < 0) return;
      if (edit.remove) {
        _people.removeAt(at);
      } else {
        _people[at] = member.copyWith(name: edit.name);
      }
    });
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
    // A name still in the box joins too. One that is here already needs nothing.
    _peopleCard.currentState?.commit();
    try {
      if (editing != null) {
        final saved = await widget.store.updateGroup(
          editing.id,
          name: _name.text,
          kind: _kind,
        );
        if (!saved) {
          _saving = false;
          return;
        }
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final id = await widget.store.addGroup(
        _name.text,
        memberNames: [
          for (final m in _people)
            if (m.id != kYouMemberId) m.name,
        ],
        kind: _kind,
      );
      if (id.isEmpty) {
        _saving = false;
        return;
      }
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
    return SnackBarInset(
      bottom: PinnedSaveBar.snackInset(context),
      child: Scaffold(
        backgroundColor: colors.background,
        body: FormScaffold(
          title: _creating ? 'New group' : 'Edit group',
          saveLabel: _creating ? 'Create group' : 'Save',
          onSave: _canSave ? _save : null,
          // Once there is something to lose, say what is missing.
          saveHint: !_canSave && _people.length > 1
              ? 'Give the group a name to create it'
              : null,
          onKeyboardDone: () => _peopleCard.currentState?.commit(),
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
              if (_creating) ...[
                const SizedBox(height: AppSpacing.sectionGap),
                FormSectionTitle('People · ${_people.length}'),
                const SizedBox(height: AppSpacing.headingToCard),
                GroupPeopleCard(
                  key: _peopleCard,
                  members: _people,
                  suggestions: groupPeopleSuggestions(widget.store, _people),
                  onAdd: _addPerson,
                  onTap: _editPerson,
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
    return TapToType(
      child: AppCard(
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
      ),
    );
  }
}
