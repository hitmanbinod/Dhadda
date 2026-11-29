import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'profile_avatar.dart';

/// Member list shared by New group and group detail. The owner ("You") is
/// always first and has no remove button.
class GroupMembersCard extends StatefulWidget {
  const GroupMembersCard({
    super.key,
    required this.members,
    required this.onAdd,
    required this.onRemove,
  });

  final List<GroupMember> members;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;

  @override
  State<GroupMembersCard> createState() => _GroupMembersCardState();
}

class _GroupMembersCardState extends State<GroupMembersCard> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _input.text.trim();
    if (name.isEmpty) return;
    widget.onAdd(name);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppCard.group(
      dividerIndent: Spacing.lg,
      children: [
        for (final member in widget.members) _row(member, colors),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md,
            vertical: Spacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: DesignTokens.formRowHeight - Spacing.sm,
                  child: TextField(
                    key: const Key('group-member-input'),
                    controller: _input,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    cursorColor: colors.accent,
                    style: AppType.body.copyWith(color: colors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Add a name',
                      hintStyle:
                          AppType.body.copyWith(color: colors.textSecondary),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('group-member-add'),
                tooltip: 'Add member',
                onPressed: _submit,
                icon: Icon(Icons.add, color: colors.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(GroupMember member, AppColors colors) {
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
          if (member.id != kYouMemberId)
            IconButton(
              tooltip: 'Remove ${member.name}',
              onPressed: () => widget.onRemove(member.id),
              icon: Icon(
                Icons.close_outlined,
                size: DesignTokens.formRowIcon,
                color: colors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
