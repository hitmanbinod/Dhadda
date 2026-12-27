import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/choice_grid.dart';
import '../widgets/form/form.dart';
import '../widgets/group_kind_grid.dart';
import '../widgets/group_members_card.dart';
import '../widgets/group_widgets.dart';
import 'group_detail_screen.dart';

/// Create or edit a group: its name, what it is for and, when creating, who is
/// in it. "You" is pre-added by the store and cannot be removed; only this
/// device's names are stored. Members of an existing group are managed on its
/// Members tab.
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
        _extraNames.any((n) => n.toLowerCase() == key);
  }

  void _add(String raw) {
    final name = raw.trim();
    if (name.isEmpty || _isMember(name)) return;
    setState(() => _extraNames.add(name));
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
    try {
      if (editing != null) {
        await widget.store.updateGroup(
          editing.id,
          name: _name.text,
          kind: _kind,
        );
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final typed = _typed.trim();
      final id = await widget.store.addGroup(
        _name.text,
        memberNames: [..._extraNames, if (typed.isNotEmpty) typed],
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
    final suggestions = _creating ? _suggestions : const <String>[];
    final count = _extraNames.length + 1;
    return Scaffold(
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
            if (_creating) ...[
              const SizedBox(height: AppSpacing.sectionGap),
              FormSectionTitle('Members · $count'),
              const SizedBox(height: AppSpacing.headingToCard),
              GroupMembersCard(
                members: [
                  const GroupMember(id: kYouMemberId, name: kYouMemberName),
                  for (final name in _extraNames)
                    GroupMember(id: 'draft-$name', name: name),
                ],
                onAdd: _add,
                onTyped: (value) => _typed = value,
                onRemove: (id) => setState(
                  () => _extraNames.removeWhere((n) => 'draft-$n' == id),
                ),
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
            ],
            const SizedBox(height: AppSpacing.sectionGap),
          ],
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
