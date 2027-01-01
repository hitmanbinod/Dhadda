import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../models.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'group_widgets.dart';
import 'profile_avatar.dart';

/// Member list shared by New group and group detail. The owner ("You") is
/// always first and has no remove button.
class GroupMembersCard extends StatefulWidget {
  const GroupMembersCard({
    super.key,
    required this.members,
    required this.onAdd,
    required this.onRemove,
    this.onTyped,
  });

  final List<GroupMember> members;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;

  /// The name still in the input, so a form can keep one that was typed but
  /// never added.
  final ValueChanged<String>? onTyped;

  @override
  State<GroupMembersCard> createState() => _GroupMembersCardState();
}

class _GroupMembersCardState extends State<GroupMembersCard> {
  final _input = TextEditingController();
  final _inputRow = GlobalKey();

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
    widget.onTyped?.call('');
    // The new row pushes the input down: keep it above the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _inputRow.currentContext;
      if (row == null || !row.mounted) return;
      Scrollable.ensureVisible(
        row,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppCard.rows(
      children: [
        for (final member in widget.members) _row(member, colors),
        Padding(
          key: _inputRow,
          padding: const EdgeInsets.fromLTRB(
            Spacing.cardInset,
            Spacing.xs,
            // The glyph, not its wider target, ends on the card's edge.
            Spacing.cardInset - (Sizes.minTap - AppIconSize.nav) / 2,
            Spacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: DesignTokens.formRowHeight - Spacing.sm,
                  child: Center(
                    child: TextField(
                      key: const Key('group-member-input'),
                      controller: _input,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onChanged: widget.onTyped,
                      // Keeps the keyboard up for the next name.
                      onEditingComplete: () {},
                      onSubmitted: (_) => _submit(),
                      cursorColor: colors.accent,
                      style: AppType.body.copyWith(color: colors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Name',
                        hintStyle: AppType.body.copyWith(
                          color: colors.textSecondary,
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('group-member-add'),
                tooltip: 'Add member',
                onPressed: _submit,
                icon: Icon(AppIcons.add, color: colors.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(GroupMember member, AppColors colors) {
    return GroupRow(
      mergeSemantics: false,
      leading: ProfileAvatar(
        name: member.name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: member.name,
      trailing: member.id == kYouMemberId
          // As tall as a remove button, so every row is the same height.
          ? const SizedBox(height: Sizes.minTap)
          : IconButton(
              tooltip: 'Remove ${member.name}',
              onPressed: () => widget.onRemove(member.id),
              icon: Icon(
                AppIcons.close,
                size: DesignTokens.formRowIcon,
                color: colors.textSecondary,
              ),
            ),
    );
  }
}
