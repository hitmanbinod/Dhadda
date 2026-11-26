import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'account_icon.dart';
import 'segmented_tabs.dart';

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
                  AccountIcon.all(
                    size: Sizes.accountIcon,
                    color: colors.accent,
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
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (widget.store.allAccounts)
                  Icon(
                    Icons.check,
                    size: DesignTokens.accountSheetCheck,
                    color: colors.expense,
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
    // chooser's meaning. Home's switcher gets a visible edit button on every
    // row (long-press stays as a shortcut) and the edit sheet owns deletion.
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
                      color: colors.expense,
                    ),
                  if (canManage)
                    SizedBox(
                      width: Spacing.tapCompact,
                      height: Spacing.tapCompact,
                      child: IconButton(
                        key: ValueKey('account-edit-${ledger.id}'),
                        tooltip: 'Edit account',
                        padding: EdgeInsets.zero,
                        onPressed: () => _openEditSheet(ledger),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: DesignTokens.accountSheetIcon,
                          color: colors.textSecondary,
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
    return Container(
      width: Sizes.accountTile,
      height: Sizes.accountTile,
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
                width: Sizes.accountTile,
                height: Sizes.accountTile,
                child: Center(
                  child: Icon(
                    Icons.add,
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

  Future<void> _openAddSheet() async {
    final nameCtrl = TextEditingController();
    final emojiCtrl = TextEditingController();
    var iconType = kAccountIconTypeIcon;
    var iconValue = kAccountIconChoices.first.key;
    var emoji = '';
    var typed = '';
    final colors = AppColors.of(context);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface2,
      barrierColor: AccountSwitcherSheet.scrimOf(context),
      shape: AccountSwitcherSheet._shape(context),
      builder: (ctx) => _ControllerHost(
        controllers: [nameCtrl, emojiCtrl],
        child: (ctx) => StatefulBuilder(
          builder: (ctx, setD) => SafeArea(
            child: SingleChildScrollView(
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
                    _accountEditor(
                      colors: colors,
                      nameCtrl: nameCtrl,
                      emojiCtrl: emojiCtrl,
                      nameKey: const Key('account-new-name'),
                      hint: 'Account name',
                      iconType: iconType,
                      iconValue: iconValue,
                      emoji: emoji,
                      typed: typed,
                      onName: (v) => setD(() => typed = v),
                      onType: (v) => setD(() => iconType = v),
                      onIcon: (v) => setD(() => iconValue = v),
                      onEmoji: (v) => setD(() => emoji = v),
                    ),
                    const SizedBox(height: Spacing.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const Key('account-new-save'),
                        onPressed:
                            typed.trim().isEmpty ||
                                (iconType == kAccountIconTypeEmoji &&
                                    emoji.isEmpty)
                            ? null
                            : () => Navigator.of(ctx).pop(true),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.accent,
                          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                        ),
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    if (saved != true || !mounted || name.isEmpty) return;
    await widget.store.addLedger(
      name,
      iconType: iconType,
      iconValue: iconType == kAccountIconTypeEmoji ? emoji : iconValue,
    );
    // Controllers are disposed by _ControllerHost when the route unmounts.
  }

  Future<void> _openEditSheet(Ledger ledger) async {
    final nameCtrl = TextEditingController(text: ledger.name);
    final emojiCtrl = TextEditingController(
      text: ledger.iconType == kAccountIconTypeEmoji ? ledger.iconValue : '',
    );
    var iconType = ledger.iconType;
    var iconValue =
        accountIconDataForKey(ledger.effectiveIconValue) != null &&
            kAccountIconChoices.any((c) => c.key == ledger.effectiveIconValue)
        ? ledger.effectiveIconValue
        : kAccountIconChoices.first.key;
    var emoji = iconType == kAccountIconTypeEmoji ? ledger.iconValue : '';
    var typed = nameCtrl.text;
    final colors = AppColors.of(context);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface2,
      barrierColor: AccountSwitcherSheet.scrimOf(context),
      shape: AccountSwitcherSheet._shape(context),
      builder: (ctx) => _ControllerHost(
        controllers: [nameCtrl, emojiCtrl],
        child: (ctx) => StatefulBuilder(
          builder: (ctx, setD) => SafeArea(
            child: SingleChildScrollView(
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
                    _accountEditor(
                      colors: colors,
                      nameCtrl: nameCtrl,
                      emojiCtrl: emojiCtrl,
                      nameKey: const Key('account-edit-name'),
                      hint: 'Account name',
                      iconType: iconType,
                      iconValue: iconValue,
                      emoji: emoji,
                      typed: typed,
                      onName: (v) => setD(() => typed = v),
                      onType: (v) => setD(() => iconType = v),
                      onIcon: (v) => setD(() => iconValue = v),
                      onEmoji: (v) => setD(() => emoji = v),
                    ),
                    if (!isBuiltInLedgerId(ledger.id)) ...[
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
                    ],
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const Key('account-edit-save'),
                        onPressed:
                            typed.trim().isEmpty ||
                                (iconType == kAccountIconTypeEmoji &&
                                    emoji.isEmpty)
                            ? null
                            : () => Navigator.of(ctx).pop('save'),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.accent,
                          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                        ),
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
      iconType: iconType,
      iconValue: iconType == kAccountIconTypeEmoji ? emoji : iconValue,
    );
  }

  /// Shared editor body: live preview, name field, Icons/Emoji toggle and the
  /// matching picker. Every spacing value comes from the 8dp scale.
  Widget _accountEditor({
    required AppColors colors,
    required TextEditingController nameCtrl,
    required TextEditingController emojiCtrl,
    required Key nameKey,
    required String hint,
    required String iconType,
    required String iconValue,
    required String emoji,
    required String typed,
    required ValueChanged<String> onName,
    required ValueChanged<String> onType,
    required ValueChanged<String> onIcon,
    required ValueChanged<String> onEmoji,
  }) {
    final isEmoji = iconType == kAccountIconTypeEmoji;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _previewTile(colors, iconType, isEmoji ? emoji : iconValue),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: TextField(
                key: nameKey,
                controller: nameCtrl,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onChanged: onName,
                cursorColor: colors.accent,
                style: AppType.body.copyWith(
                  fontSize: DesignTokens.accountSheetNameSize,
                  color: colors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: hint,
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
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        SegmentedTabs(
          labels: const ['Icons', 'Emoji'],
          selectedIndex: isEmoji ? 1 : 0,
          onChanged: (i) =>
              onType(i == 1 ? kAccountIconTypeEmoji : kAccountIconTypeIcon),
        ),
        const SizedBox(height: Spacing.md),
        if (isEmoji)
          _emojiPicker(colors, emojiCtrl, emoji, onEmoji)
        else
          _iconPicker(colors, iconValue, onIcon),
      ],
    );
  }

  Widget _previewTile(AppColors colors, String type, String value) => Container(
    width: Sizes.accountTile,
    height: Sizes.accountTile,
    decoration: BoxDecoration(
      color: colors.accent.withValues(
        alpha: DesignTokens.accountSheetTileFillAlpha,
      ),
      borderRadius: BorderRadius.circular(DesignTokens.accountSheetTileRadius),
    ),
    child: Center(
      child: AccountIcon(
        key: const Key('account-icon-preview'),
        iconType: type,
        iconValue: value,
        color: colors.accent,
      ),
    ),
  );

  Widget _iconPicker(
    AppColors colors,
    String selected,
    ValueChanged<String> onPick,
  ) {
    return GridView.count(
      crossAxisCount: 5,
      crossAxisSpacing: Spacing.sm,
      mainAxisSpacing: Spacing.sm,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final choice in kAccountIconChoices)
          InkWell(
            key: ValueKey('account-icon-${choice.key}'),
            onTap: () => onPick(choice.key),
            child: Center(
              child: Container(
                width: Sizes.accountPickerTile,
                height: Sizes.accountPickerTile,
                decoration: BoxDecoration(
                  border: choice.key == selected
                      ? Border.all(
                          color: colors.accent,
                          width: Sizes.accountIconStroke,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(Radii.icon),
                ),
                child: Icon(
                  choice.value,
                  size: Sizes.accountIcon,
                  color: choice.key == selected
                      ? colors.accent
                      : colors.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  static const _emojiChoices = [
    '🌱',
    '✈️',
    '🏠',
    '🎁',
    '🏋️',
    '💼',
    '🧳',
    '🎓',
    '🐶',
    '🧾',
  ];

  Widget _emojiPicker(
    AppColors colors,
    TextEditingController ctrl,
    String selected,
    ValueChanged<String> onPick,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('account-emoji-field'),
          controller: ctrl,
          textAlign: TextAlign.center,
          onChanged: (value) {
            final one = singleAccountEmoji(value);
            if (one != value) {
              ctrl.value = ctrl.value.copyWith(
                text: one,
                selection: TextSelection.collapsed(offset: one.length),
              );
            }
            onPick(one);
          },
          cursorColor: colors.accent,
          style: const TextStyle(fontSize: Sizes.accountTile),
          decoration: InputDecoration(
            hintText: 'Type an emoji',
            hintStyle: AppType.body.copyWith(color: colors.textSecondary),
            filled: true,
            fillColor: colors.field,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.input),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final emoji in _emojiChoices)
              InkWell(
                key: ValueKey('account-emoji-$emoji'),
                onTap: () {
                  ctrl.value = ctrl.value.copyWith(
                    text: emoji,
                    selection: TextSelection.collapsed(offset: emoji.length),
                  );
                  onPick(emoji);
                },
                child: Container(
                  width: Sizes.accountPickerTile,
                  height: Sizes.accountPickerTile,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: emoji == selected
                        ? Border.all(
                            color: colors.accent,
                            width: Sizes.accountIconStroke,
                          )
                        : null,
                    borderRadius: BorderRadius.circular(Radii.icon),
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Owns the sheet's text controllers so they are disposed exactly when the
/// modal route leaves the tree (not while a notify still rebuilds it).
class _ControllerHost extends StatefulWidget {
  const _ControllerHost({required this.controllers, required this.child});

  final List<TextEditingController> controllers;
  final Widget Function(BuildContext context) child;

  @override
  State<_ControllerHost> createState() => _ControllerHostState();
}

class _ControllerHostState extends State<_ControllerHost> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child(context);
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
