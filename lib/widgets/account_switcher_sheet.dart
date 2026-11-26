import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'account_mode_icon.dart';

/// Bottom-sheet account switcher opened from the account icon on Home.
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

  static ShapeBorder _shape(BuildContext context) => RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DesignTokens.accountSheetRadius),
        ),
        side: BorderSide(
          color: AppColors.of(context).cardBorder,
          width: DesignTokens.formDividerWidth,
        ),
      );

  /// Black scrim at the account-sheet opacity, from the theme's shadow role.
  static Color scrimOf(BuildContext context) => AppColors.of(context).shadow
      .withValues(alpha: DesignTokens.accountSheetScrimAlpha);

  static Future<void> show(BuildContext context, ExpenseStore store) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: scrimOf(context),
      shape: _shape(context),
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
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: scrimOf(context),
      shape: _shape(context),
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
  Future<void> _choose(String id) async {
    if (widget.onPick != null) {
      widget.onPick!(id);
      return;
    }
    final ok = await widget.store.setCurrentLedger(id);
    if (!ok || !mounted) return;
    Navigator.of(context).pop();
  }

  /// Combined view is only offered by the Home switcher: form pick mode needs
  /// a real ledger id, so it never appears there.
  Future<void> _chooseAll() async {
    await widget.store.selectAllAccounts();
    if (mounted) Navigator.of(context).pop();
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
          MediaQuery.viewInsetsOf(context).bottom +
              DesignTokens.accountSheetBottomPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _handle(colors),
            const SizedBox(height: Spacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
              child: Text(
                widget.onPick != null ? 'Account' : 'Accounts',
                style: AppType.title.copyWith(
                  fontSize: DesignTokens.accountSheetTitleSize,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: Spacing.sm),
            if (widget.onPick == null) _allRow(colors),
            for (final ledger in store.ledgers()) ...[
              _row(
                colors: colors,
                ledger: ledger,
                selected: widget.selectedId != null
                    ? ledger.id == widget.selectedId
                    : !store.allAccounts && ledger.id == store.currentLedgerId,
                divider: ledger.id != store.ledgers().last.id,
              ),
            ],
            _addRow(colors),
          ],
        ),
      ),
    );
  }

  Widget _handle(AppColors colors) => Center(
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
      );

  /// Permanent first row of the Home switcher. Uses the same glyph and check
  /// language as the individual books, so "all selected" is unambiguous.
  Widget _allRow(AppColors colors) {
    return InkWell(
      key: const Key('account-all'),
      onTap: _chooseAll,
      child: Column(
        children: [
          SizedBox(
            height: DesignTokens.accountSheetRowHeight,
            child: Row(
              children: [
                _tile(
                  colors,
                  AccountModeIcon(
                    AccountMode.all,
                    size: DesignTokens.accountSheetIcon,
                    color: colors.accent,
                  ),
                  filled: true,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    'All accounts',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.accountSheetNameSize,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (widget.store.allAccounts)
                  Icon(
                    Icons.check,
                    size: DesignTokens.accountSheetCheck,
                    color: colors.accent,
                  ),
              ],
            ),
          ),
          Divider(
            height: DesignTokens.formDividerWidth,
            thickness: DesignTokens.formDividerWidth,
            indent: DesignTokens.accountSheetHairlineIndent,
            color: colors.hairline,
          ),
        ],
      ),
    );
  }

  Widget _row({
    required AppColors colors,
    required Ledger ledger,
    required bool selected,
    required bool divider,
  }) {
    return GestureDetector(
      onLongPress: isBuiltInLedgerId(ledger.id)
          ? null
          : () => _openEditSheet(ledger),
      child: InkWell(
        key: ValueKey('account-${ledger.id}'),
        onTap: () => _choose(ledger.id),
        child: Column(
          children: [
            SizedBox(
              height: DesignTokens.accountSheetRowHeight,
              child: Row(
                children: [
                  _tile(
                    colors,
                    Icon(
                      ledger.iconData,
                      size: DesignTokens.accountSheetIcon,
                      color: colors.accent,
                    ),
                    filled: true,
                  ),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Text(
                      ledger.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.accountSheetNameSize,
                        color: colors.textPrimary,
                      ),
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
            if (divider)
              Divider(
                height: DesignTokens.formDividerWidth,
                thickness: DesignTokens.formDividerWidth,
                indent: DesignTokens.accountSheetHairlineIndent,
                color: colors.hairline,
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(AppColors colors, Widget icon, {required bool filled}) {
    return Container(
      width: DesignTokens.accountSheetTile,
      height: DesignTokens.accountSheetTile,
      decoration: BoxDecoration(
        color: filled
            ? colors.accent.withValues(
                alpha: DesignTokens.accountSheetTileFillAlpha,
              )
            : null,
        borderRadius: BorderRadius.circular(
          DesignTokens.accountSheetTileRadius,
        ),
      ),
      child: Center(child: icon),
    );
  }

  Widget _addRow(AppColors colors) {
    return InkWell(
      key: const Key('account-add'),
      onTap: _openAddSheet,
      child: SizedBox(
        height: DesignTokens.accountSheetRowHeight,
        child: Row(
          children: [
            CustomPaint(
              painter: _DashedTilePainter(
                color: colors.accent,
                strokeWidth: DesignTokens.accountSheetAddBorderWidth,
                dash: DesignTokens.accountSheetDashLength,
                gap: DesignTokens.accountSheetDashGap,
                radius: DesignTokens.accountSheetTileRadius,
              ),
              child: SizedBox(
                width: DesignTokens.accountSheetTile,
                height: DesignTokens.accountSheetTile,
                child: Center(
                  child: Icon(
                    Icons.add,
                    size: DesignTokens.accountSheetIcon,
                    color: colors.accent,
                  ),
                ),
              ),
            ),
            const SizedBox(width: Spacing.md),
            Text(
              'Add account',
              style: AppType.body.copyWith(
                fontSize: DesignTokens.accountSheetNameSize,
                fontWeight: FontWeight.w500,
                color: colors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddSheet() async {
    final nameCtrl = TextEditingController();
    var icon = 0;
    var typed = '';
    final colors = AppColors.of(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface2,
      barrierColor: AccountSwitcherSheet.scrimOf(context),
      shape: AccountSwitcherSheet._shape(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              DesignTokens.accountSheetHorizontalPadding,
              DesignTokens.accountSheetTopPadding,
              DesignTokens.accountSheetHorizontalPadding,
              MediaQuery.viewInsetsOf(ctx).bottom +
                  DesignTokens.accountSheetBottomPadding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _handle(colors),
                const SizedBox(height: Spacing.md),
                Text(
                  'Add account',
                  style: AppType.title.copyWith(
                    fontSize: DesignTokens.accountSheetTitleSize,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: Spacing.md),
                TextField(
                  key: const Key('account-new-name'),
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onChanged: (value) => setD(() => typed = value),
                  cursorColor: colors.accent,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.accountSheetNameSize,
                    color: colors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Account name',
                    hintStyle: AppType.body.copyWith(
                      fontSize: DesignTokens.accountSheetNameSize,
                      color: colors.textSecondary,
                    ),
                    filled: true,
                    fillColor: colors.field,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.input),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: Spacing.md),
                _iconGrid(ctx, colors, icon, (value) => setD(() => icon = value)),
                const SizedBox(height: Spacing.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('account-new-save'),
                    onPressed: typed.trim().isEmpty
                        ? null
                        : () => Navigator.of(ctx).pop(true),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.accent,
                      minimumSize: const Size(
                        Sizes.minTap,
                        Sizes.minTap,
                      ),
                    ),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (saved != true || !mounted || name.isEmpty) return;
    await widget.store.addLedger(name, icon: icon == 0 ? null : icon);
  }

  Future<void> _openEditSheet(Ledger ledger) async {
    final nameCtrl = TextEditingController(text: ledger.name);
    var icon = ledger.icon;
    var typed = nameCtrl.text;
    final colors = AppColors.of(context);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface2,
      barrierColor: AccountSwitcherSheet.scrimOf(context),
      shape: AccountSwitcherSheet._shape(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              DesignTokens.accountSheetHorizontalPadding,
              DesignTokens.accountSheetTopPadding,
              DesignTokens.accountSheetHorizontalPadding,
              MediaQuery.viewInsetsOf(ctx).bottom +
                  DesignTokens.accountSheetBottomPadding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _handle(colors),
                const SizedBox(height: Spacing.md),
                Text(
                  'Edit account',
                  style: AppType.title.copyWith(
                    fontSize: DesignTokens.accountSheetTitleSize,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: Spacing.md),
                TextField(
                  key: const Key('account-edit-name'),
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (value) => setD(() => typed = value),
                  cursorColor: colors.accent,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.accountSheetNameSize,
                    color: colors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: colors.field,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.input),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: Spacing.md),
                _iconGrid(ctx, colors, icon, (value) => setD(() => icon = value)),
                const SizedBox(height: Spacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const Key('account-delete'),
                    onPressed: () => Navigator.of(ctx).pop('delete'),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.expense,
                      minimumSize: const Size(
                        Sizes.minTap,
                        Sizes.minTap,
                      ),
                    ),
                    child: const Text('Delete account'),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const Key('account-edit-save'),
                    onPressed: typed.trim().isEmpty
                        ? null
                        : () => Navigator.of(ctx).pop('save'),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.accent,
                      minimumSize: const Size(
                        Sizes.minTap,
                        Sizes.minTap,
                      ),
                    ),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    if (result == null || !mounted) return;
    if (result == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete account?'),
          content: const Text(
            'Its entries and loans move to Personal. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.expense,
                foregroundColor: colors.onAccent,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (ok == true) await widget.store.deleteLedger(ledger.id);
      return;
    }
    await widget.store.renameLedger(
      ledger.id,
      typed.trim(),
      icon: icon == 0 ? null : icon,
    );
  }

  Widget _iconGrid(
    BuildContext ctx,
    AppColors colors,
    int selected,
    ValueChanged<int> onPick,
  ) {
    return GridView.count(
      crossAxisCount: 6,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final choice in kIconChoices)
          InkWell(
            key: ValueKey('account-icon-${choice.codePoint}'),
            onTap: () => onPick(choice.codePoint),
            child: Center(
              child: Container(
                width: DesignTokens.accountSheetTile,
                height: DesignTokens.accountSheetTile,
                decoration: BoxDecoration(
                  color: choice.codePoint == selected
                      ? colors.selectedFill
                      : null,
                  borderRadius: BorderRadius.circular(
                    DesignTokens.accountSheetTileRadius,
                  ),
                ),
                child: Icon(
                  choice,
                  size: DesignTokens.accountSheetIcon,
                  color: choice.codePoint == selected
                      ? colors.accent
                      : colors.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Dashed outline for the "Add account" plus tile.
class _DashedTilePainter extends CustomPainter {
  const _DashedTilePainter({
    required this.color,
    required this.strokeWidth,
    required this.dash,
    required this.gap,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double dash;
  final double gap;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    for (final metric in path.computeMetrics()) {
      var at = 0.0;
      while (at < metric.length) {
        final end = (at + dash).clamp(0.0, metric.length);
        canvas.drawPath(_extract(metric, at, end), paint);
        at = end + gap;
      }
    }
  }

  Path _extract(PathMetric metric, double start, double end) =>
      metric.extractPath(start, end);

  @override
  bool shouldRepaint(covariant _DashedTilePainter oldDelegate) =>
      color != oldDelegate.color ||
      strokeWidth != oldDelegate.strokeWidth ||
      dash != oldDelegate.dash ||
      gap != oldDelegate.gap ||
      radius != oldDelegate.radius;
}
