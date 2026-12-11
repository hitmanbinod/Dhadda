import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/form/form.dart';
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

  const NewGroupScreen({super.key, required this.store, this.editing});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  static const _maxSuggestions = 8;

  late final TextEditingController _name = TextEditingController(
    text: widget.editing?.name ?? '',
  );
  late String _kind = switch (widget.editing) {
    null => kGroupTrip,
    final g => g.kind.isEmpty ? kGroupOther : g.kind,
  };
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

  Future<void> _save() async {
    if (!_canSave || _saving) return;
    _saving = true;
    final editing = widget.editing;
    if (editing != null) {
      await widget.store.updateGroup(editing.id, name: _name.text, kind: _kind);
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
    // Straight into the new group, where the first expense gets added.
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (_) => GroupDetailScreen(store: widget.store, groupId: id),
      ),
    );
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
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            _nameCard(colors),
            const SizedBox(height: Spacing.block),
            Row(
              children: [
                for (final kind in kGroupKinds) ...[
                  if (kind != kGroupKinds.first)
                    const SizedBox(width: Spacing.sm),
                  Expanded(child: _kindTile(kind, colors)),
                ],
              ],
            ),
            if (_creating) ...[
              const SizedBox(height: AppSpacing.sectionGap),
              Text(
                'Members · $count',
                style: AppType.title.copyWith(color: colors.textPrimary),
              ),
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
                const SizedBox(height: Spacing.block),
                Text(
                  'Added before',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: AppFilterChip.gap,
                  runSpacing: AppFilterChip.gap,
                  children: [
                    for (final name in suggestions)
                      AppFilterChip(
                        key: Key('new-group-suggestion-$name'),
                        label: name,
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
            groupIconTile(groupKindIcon(_kind), colors.accent),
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

  Widget _kindTile(String kind, AppColors colors) {
    final selected = kind == _kind;
    final ink = selected ? colors.accent : colors.textSecondary;
    return ChoiceTile(
      key: Key('new-group-kind-$kind'),
      label: groupKindLabel(kind),
      icon: groupKindIcon(kind),
      selected: selected,
      onTap: () => setState(() => _kind = kind),
      padding: const EdgeInsets.symmetric(vertical: Spacing.md),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(groupKindIcon(kind), size: AppIconSize.row, color: ink),
          const SizedBox(height: Spacing.xs),
          Text(
            groupKindLabel(kind),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(color: ink),
          ),
        ],
      ),
    );
  }
}
