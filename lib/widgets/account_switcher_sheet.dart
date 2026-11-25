import 'package:flutter/material.dart';

import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Bottom-sheet account switcher opened from the bank icon on Home.
/// Lists the real books ([ExpenseStore.ledgers]) — never payment methods.
class AccountSwitcherSheet extends StatefulWidget {
  const AccountSwitcherSheet({
    super.key,
    required this.store,
    this.selectedId,
    this.onPick,
  });

  final ExpenseStore store;

  /// Marks this id instead of the global active book (form-field mode).
  final String? selectedId;

  /// When set, tapping a row picks a ledger for a form field and leaves the
  /// active book untouched. Without it the sheet is Home's account switcher.
  final ValueChanged<String>? onPick;

  static Future<void> show(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DesignTokens.accountSheetRadius),
        ),
      ),
      builder: (context) => SafeArea(
        child: AccountSwitcherSheet(store: store),
      ),
    );
  }

  /// Pick a ledger for an entry. Returns null when the sheet is dismissed.
  static Future<String?> pick(
    BuildContext context,
    ExpenseStore store,
    String selectedId,
  ) {
    final colors = AppColors.of(context);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DesignTokens.accountSheetRadius),
        ),
      ),
      builder: (context) => SafeArea(
        child: AccountSwitcherSheet(
          store: store,
          selectedId: selectedId,
          onPick: (id) => Navigator.of(context).pop(id),
        ),
      ),
    );
  }

  @override
  State<AccountSwitcherSheet> createState() => _AccountSwitcherSheetState();
}

class _AccountSwitcherSheetState extends State<AccountSwitcherSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  String _typed = '';

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _choose(String id) async {
    if (widget.onPick != null) {
      widget.onPick!(id);
      return;
    }
    final ok = await widget.store.setCurrentLedger(id);
    if (!ok || !mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _add() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final id = await widget.store.addLedger(name);
    if (id.isEmpty || !mounted) return;
    _nameCtrl.clear();
    setState(() => _typed = '');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final store = widget.store;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => Padding(
        padding: EdgeInsets.fromLTRB(
          DesignTokens.accountSheetHorizontalPadding,
          DesignTokens.accountSheetTopPadding,
          DesignTokens.accountSheetHorizontalPadding,
          MediaQuery.of(context).viewInsets.bottom +
              DesignTokens.accountSheetBottomPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: DesignTokens.accountSheetHandleWidth,
                height: DesignTokens.accountSheetHandleHeight,
                decoration: BoxDecoration(
                  color: colors.textSecondary.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(
                    DesignTokens.accountSheetHandleHeight / 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: Spacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
              child: Text(
                widget.onPick != null ? 'Account' : 'Accounts',
                style: AppType.title,
              ),
            ),
            const SizedBox(height: Spacing.sm),
            for (final ledger in store.ledgers())
              _row(
                colors: colors,
                label: ledger.name,
                selected: ledger.id ==
                    (widget.selectedId ?? store.currentLedgerId),
                onTap: () => _choose(ledger.id),
              ),
            const SizedBox(height: Spacing.sm),
            _addRow(colors),
          ],
        ),
      ),
    );
  }

  Widget _row({
    required AppColors colors,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.iconRadius,
        child: SizedBox(
          height: DesignTokens.accountSheetRowHeight,
          child: Row(
            children: [
              Icon(
                Icons.account_balance_outlined,
                size: DesignTokens.accountSheetIcon,
                color: colors.textSecondary,
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(color: colors.textPrimary),
                ),
              ),
              if (selected)
                Icon(
                  Icons.check,
                  size: DesignTokens.accountSheetCheck,
                  color: colors.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addRow(AppColors colors) {
    return SizedBox(
      height: DesignTokens.accountSheetRowHeight,
      child: Row(
        children: [
          Icon(
            Icons.add,
            size: DesignTokens.accountSheetIcon,
            color: colors.textSecondary,
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: TextField(
              key: const Key('account-new-name'),
              controller: _nameCtrl,
              textInputAction: TextInputAction.done,
              onChanged: (value) => setState(() => _typed = value),
              onSubmitted: (_) => _add(),
              style: AppType.body.copyWith(color: colors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Add account',
                hintStyle: AppType.body.copyWith(color: colors.textSecondary),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          TextButton(
            key: const Key('account-new-save'),
            onPressed: _typed.trim().isEmpty ? null : _add,
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
