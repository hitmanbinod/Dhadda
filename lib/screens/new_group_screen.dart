import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../format.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/form/form.dart';
import '../widgets/group_members_card.dart';

/// Full-screen New group form. "You" is pre-added by the store and cannot be
/// removed; only this device's names are stored.
class NewGroupScreen extends StatefulWidget {
  final ExpenseStore store;

  const NewGroupScreen({super.key, required this.store});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final _name = TextEditingController();
  final List<String> _extraNames = [];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _canSave => _name.text.trim().isNotEmpty;

  Future<void> _save() async {
    if (!_canSave) return;
    await widget.store.addGroup(_name.text, memberNames: _extraNames);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: 'New group',
        saveLabel: 'Save group',
        onSave: _canSave ? _save : null,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: SizedBox(
                height: DesignTokens.formRowHeight,
                child: TextField(
                  key: const Key('new-group-name'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  cursorColor: colors.accent,
                  style: AppType.body.copyWith(color: colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Group name',
                    hintStyle:
                        AppType.body.copyWith(color: colors.textSecondary),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Spacing.section),
            Text(
              'Members',
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.headingToCard),
            GroupMembersCard(
              members: [
                const GroupMember(id: kYouMemberId, name: kYouMemberName),
                for (final name in _extraNames)
                  GroupMember(id: 'draft-${name.toLowerCase()}', name: name),
              ],
              onAdd: (name) {
                if (_extraNames.any(
                  (n) => n.toLowerCase() == name.toLowerCase(),
                )) {
                  return;
                }
                setState(() => _extraNames.add(name));
              },
              onRemove: (_) {},
            ),
            const SizedBox(height: Spacing.xl),
          ],
        ),
      ),
    );
  }
}
