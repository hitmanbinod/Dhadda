import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'account_icon.dart';
import 'app_icon.dart';
import 'form/form_sheet.dart';
import 'delete.dart';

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
    borderRadius: AppShape.of(context).sheetRadius,
    side: BorderSide(
      color: AppColors.of(context).cardBorder,
      width: DesignTokens.formDividerWidth,
    ),
  );

  /// Black scrim at the account-sheet opacity, from the theme's shadow role.
  static Color scrimOf(BuildContext context) =>
      AppColors.of(context).shadow
          .withValues(alpha: DesignTokens.accountSheetScrimAlpha);

  static Future<void> show(BuildContext context, ExpenseStore store) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: scrimOf(context),
      shape: _shape(context),
      builder: (context) => SafeArea(child: AccountSwitcherSheet(store: store)),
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
          AppSpacing.page,
          DesignTokens.accountSheetTopPadding,
          AppSpacing.page,
          MediaQuery.viewInsetsOf(context).bottom +
              DesignTokens.accountSheetBottomPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _handle(colors),
            const SizedBox(height: Spacing.xs),
            FormSheetTitle(widget.onPick != null ? 'Account' : 'Accounts'),
            const SizedBox(height: Spacing.xs),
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

  Widget _handle(AppColors colors) => _sheetHandle(colors);

  /// Permanent first row of the Home switcher. Selection is shown by an
  /// accent label only, the same language as the individual books.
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
                  AccountIcon.all(
                    size: Sizes.accountIcon,
                    color: colors.textSecondary,
                  ),
                  filled: true,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    'All Accounts',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.accountSheetNameSize,
                      fontWeight: widget.store.allAccounts
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: widget.store.allAccounts
                          ? colors.accent
                          : colors.textPrimary,
                    ),
                  ),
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
    // Form pick mode only picks a ledger: editing there would change the
    // chooser's meaning. In the Home switcher a long press opens the edit
    // sheet; rows carry no pencil icon.
    final canManage = widget.onPick == null;
    return GestureDetector(
      onLongPress: canManage ? () => _openEditSheet(ledger) : null,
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
                    AccountIcon.forLedger(
                      ledger,
                      size: Sizes.accountIcon,
                      color: colors.textSecondary,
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
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected ? colors.accent : colors.textPrimary,
                      ),
                    ),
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
    return AppIconTile(
      style: AppIconTiles.medium,
      tint: colors.accent,
      alwaysFilled: filled,
      child: icon,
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
                width: Sizes.accountTile,
                height: Sizes.accountTile,
                child: Center(
                  child: Icon(
                    AppIcons.add,
                    size: Sizes.accountIcon,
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

  Future<void> _openAddSheet() => showAccountAddSheet(context, widget.store);

  Future<void> _openEditSheet(Ledger ledger) =>
      showAccountEditSheet(context, widget.store, ledger);
}

Widget _sheetHandle(AppColors colors) => Center(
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

/// Add-account form, shared by the sheet's Add row and the Home picker.
/// Uses the same [FormSheet] as every other add/customise flow.
Future<void> showAccountAddSheet(
  BuildContext context,
  ExpenseStore store,
) async {
  final choice = await showFormSheet(
    context,
    title: 'Add account',
    namePlaceholder: 'Account name',
    iconSet: FormIconSet.account,
    cta: 'Create',
    nameKey: const Key('account-new-name'),
    ctaKey: const Key('account-new-save'),
    existingNames: store.ledgers().map((l) => l.name),
    recentIcons: store.recentAccountIcons,
    recentEmoji: store.recentAccountEmoji,
  );
  if (choice == null || choice.name.isEmpty || !context.mounted) return;
  await store.addLedger(
    choice.name,
    iconType: choice.iconType,
    iconValue: choice.iconValue,
  );
  store.rememberAccountChoice(choice.iconType, choice.iconValue);
}

/// Edit/delete form, shared by the switcher's and the picker's long press.
Future<void> showAccountEditSheet(
  BuildContext context,
  ExpenseStore store,
  Ledger ledger,
) async {
  final colors = AppColors.of(context);
  var delete = false;
  final choice = await showFormSheet(
    context,
    title: 'Edit account',
    namePlaceholder: 'Account name',
    iconSet: FormIconSet.account,
    cta: 'Save',
    initialName: ledger.name,
    initialIconType: ledger.iconType,
    initialIconValue: ledger.effectiveIconValue,
    nameKey: const Key('account-edit-name'),
    ctaKey: const Key('account-edit-save'),
    deleteKey: const Key('account-delete'),
    onDelete: isBuiltInLedgerId(ledger.id) ? null : () => delete = true,
    existingNames: store
        .ledgers()
        .where((l) => l.id != ledger.id)
        .map((l) => l.name),
    recentIcons: store.recentAccountIcons,
    recentEmoji: store.recentAccountEmoji,
  );
  if (!context.mounted) return;
  if (delete) {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final sheet = ModalRoute.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text('Entries move to Personal.'),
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
    if (ok == true) {
      // Close the switcher so the Undo prompt is not hidden behind it.
      if (sheet is ModalBottomSheetRoute && sheet.isCurrent) navigator.pop();
      await deleteLedgerWithUndo(messenger, store, ledger.id);
    }
    return;
  }
  if (choice == null || choice.name.isEmpty) return;
  await store.renameLedger(
    ledger.id,
    choice.name.trim(),
    iconType: choice.iconType,
    iconValue: choice.iconValue,
  );
  store.rememberAccountChoice(choice.iconType, choice.iconValue);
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
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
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
