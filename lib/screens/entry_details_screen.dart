import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../format.dart';
import '../receipts.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/account_icon.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/category_icon.dart';
import '../widgets/delete.dart';
import '../widgets/form/form.dart';
import '../widgets/money_text.dart';
import '../widgets/popup_menu.dart';
import '../widgets/receipt_preview.dart';
import '../widgets/receipt_viewer.dart';
import '../widgets/sms_origin_section.dart';
import '../widgets/split_sheet.dart';
import '../widgets/split_with_section.dart';
import '../widgets/top_bar_action.dart';
import 'add_screen.dart';
import 'lent_screen.dart' show LoanAddRequest;

/// Plain text, one line, in the style of the event share: note or merchant,
/// amount, category, date, payment, and the account only when it is not the
/// default one.
@visibleForTesting
String entryShareText(ExpenseStore store, Txn txn) {
  final label = txn.note.trim().isNotEmpty
      ? txn.note.trim()
      : (txn.merchant ?? '').trim();
  final parts = <String>[
    if (label.isNotEmpty) label,
    money(txn.amount, store.currencySymbol),
    store.categoryOf(txn.categoryId).name,
    dayStr(txn.dateTime),
    store.accountName(txn.effectiveAccountId),
    if (txn.ledgerId != kPersonalLedgerId) store.ledgerOf(txn.ledgerId).name,
  ];
  return parts.join(', ');
}

/// Read-only detail view for one entry. Edit pushes the shared form; Delete
/// uses the existing Undo snackbar. Receipts are app-private files keyed by
/// the entry id, so they are loaded here rather than stored on [Txn].
class EntryDetailsScreen extends StatefulWidget {
  const EntryDetailsScreen({super.key, required this.store, required this.txn});

  final ExpenseStore store;
  final Txn txn;

  @override
  State<EntryDetailsScreen> createState() => _EntryDetailsScreenState();
}

class _EntryDetailsScreenState extends State<EntryDetailsScreen> {
  late Txn _txn;
  ReceiptStore? _receiptStore;
  List<String> _receipts = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _txn = widget.txn;
    _reload();
  }

  bool get _income => !_txn.isExpense;

  Future<void> _reload() async {
    final receiptStore = await ReceiptStore.create();
    if (!mounted) return;
    final paths = await receiptStore.forEntryPaths(_txn.id);
    if (!mounted) return;
    final fresh = widget.store.transactions.where((t) => t.id == _txn.id);
    setState(() {
      _receiptStore = receiptStore;
      _receipts = paths;
      if (fresh.isNotEmpty) _txn = fresh.first;
    });
  }

  // ---------- actions ----------

  Future<void> _openEditor() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            AddScreen(onSaved: () {}, txn: _txn, initialReceipts: _receipts),
      ),
    );
    if (!mounted) return;
    if (!widget.store.transactions.any((t) => t.id == _txn.id)) {
      Navigator.of(context).pop();
      return;
    }
    await _reload();
  }

  Future<void> _deleteEntry() async {
    final navigator = Navigator.of(context);
    await deleteWithUndo(
      context,
      widget.store,
      _txn,
      beforeDelete: navigator.pop,
    );
  }

  /// Opens the Split sheet (prefilled when the entry is already split) and
  /// saves it. Removing a person who has repayments asks first.
  Future<void> _split() async {
    final store = widget.store;
    final txn = _txn;
    final parts = await showSplitSheet(
      context,
      store,
      txn,
      existing: store.splitsOf(txn.id),
    );
    if (parts == null || !mounted) return;
    var confirm = false;
    final risky = store.splitRemovalsWithActivity(txn.id, parts);
    if (risky.isNotEmpty) {
      confirm = await _confirmRemoval(risky) == true;
      if (!confirm || !mounted) return;
    }
    final ok = await store.splitTransaction(
      txn.id,
      parts,
      confirmRemovals: confirm,
    );
    if (!ok && mounted) {
      AppSnackBar.show(context, 'Could not split this transaction.');
    }
  }

  Future<bool?> _confirmRemoval(List<Loan> loans) {
    final colors = AppColors.of(context);
    final names = loans.map((l) => l.person).join(', ');
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove from split?'),
        content: Text(
          '$names already paid something back. Removing them deletes '
          'their loan and its repayments.',
        ),
        actions: [
          TextButton(
            key: const Key('split-remove-keep'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            key: const Key('split-remove-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.expense,
              foregroundColor: colors.onAccent,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  /// Shows the loan in Ledger: leaves this page, switches to the Ledger tab
  /// and expands the loan there.
  void _openLoan(Loan loan) {
    final request = LoanAddRequest.current;
    if (request == null) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    request.openLoan(loan.id);
  }

  Future<void> _askWhatWasThis() async {
    final txn = _txn;
    final store = widget.store;
    final merchant = (txn.merchant ?? '').trim();
    final label = merchant.isNotEmpty
        ? merchant
        : txn.note.trim().isNotEmpty
        ? txn.note.trim()
        : store.categoryOf(txn.categoryId).name;
    final answer = await showWhatWasThis(
      context,
      subtitle:
          '$label \u00B7 '
          '${moneyOrHidden(txn.amount, store.hideBalance, store.currencySymbol)}',
      income: _income,
      split: store.splitsOf(txn.id).isNotEmpty,
    );
    if (!mounted) return;
    switch (answer) {
      case SmsAnswer.moved:
        await _markMoved();
      case SmsAnswer.shared:
        await _split();
      case null:
        break;
    }
  }

  /// The entry was the owner's own money: it goes, with Undo. Its receipts
  /// stay until the Undo has gone, as for a delete.
  Future<void> _markMoved() async {
    final store = widget.store;
    final id = _txn.id;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final move = await store.moveCaptured(id);
    if (move == null) {
      AppSnackBar.showOn(messenger, 'Could not save. Nothing was changed.');
      return;
    }
    if (mounted) navigator.pop();
    AppSnackBar.undo(
      messenger,
      'Moved, not counted',
      icon: AppIcons.movedMoney,
      onUndo: () async {
        if (!await store.undoMove(move)) {
          AppSnackBar.showOn(messenger, 'Could not undo.');
        }
      },
      onExpire: () {
        if (!store.transactions.any((t) => t.id == id)) {
          unawaited(cleanEntryReceipts(id));
        }
      },
    );
  }

  Future<void> _share() async {
    try {
      await SharePlus.instance
          .share(ShareParams(text: entryShareText(widget.store, _txn)));
    } catch (_) {
      if (mounted) AppSnackBar.show(context, 'Could not open the share sheet.');
    }
  }

  Future<void> _chooseSource({
    required Future<void> Function(bool camera) run,
  }) async {
    await showPopupChooser(
      context,
      title: 'Choose photo',
      items: [
        PopupItem(
          icon: AppIcons.camera,
          label: 'Camera',
          onTap: () => run(true),
        ),
        PopupItem(
          icon: AppIcons.image,
          label: 'Gallery',
          onTap: () => run(false),
        ),
      ],
    );
  }

  Future<List<String>> _capture({required bool camera}) async {
    final picker = ImagePicker();
    final XFile? one;
    if (camera) {
      await ReceiptCameraPermission.ensureOnce();
      one = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } else {
      // System photo picker: no storage permission, no intermediate screen.
      one = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
        requestFullMetadata: false,
      );
    }
    if (one == null) return const [];
    final store = _receiptStore ?? await ReceiptStore.create();
    return [
      await store.savePickedBytes(
        await one.readAsBytes(),
        prefix: camera ? 'camera' : 'gallery',
      ),
    ];
  }

  Future<void> _addReceipt(bool camera) async {
    setState(() => _busy = true);
    try {
      final added = await _capture(camera: camera);
      if (added.isEmpty || !mounted) return;
      final store = _receiptStore ?? await ReceiptStore.create();
      await _showAttached(store, await store.attach(_txn.id, added));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not add the photo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showAttached(ReceiptStore store, List<String> paths) async {
    for (final path in paths) {
      if (!mounted) return;
      await ReceiptStrip.prepare(context, path, store);
    }
    await _reload();
  }

  Future<void> _replaceOne(int index, {required bool camera}) async {
    setState(() => _busy = true);
    try {
      final added = await _capture(camera: camera);
      if (added.isEmpty || !mounted) return;
      final store = _receiptStore ?? await ReceiptStore.create();
      final old = _receipts[index];
      if (isCapturedReceiptPath(old)) {
        await cleanupCapturedPaths([old]);
      } else {
        await store.removeOne(old);
      }
      await _showAttached(store, await store.attach(_txn.id, added));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not add the photo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteReceipt() async {
    final colors = AppColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete receipt?'),
        content: const Text('The photo will be removed from this phone.'),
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
    if (ok != true) return;
    await _discard([..._receipts]);
  }

  /// Takes photos off the entry and offers Undo; they are erased once it goes.
  Future<void> _discard(List<String> paths) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final store = _receiptStore ?? await ReceiptStore.create();
    final discarded = await store.discard(paths);
    AppSnackBar.undo(
      messenger,
      'Receipt deleted',
      onUndo: () async {
        await discarded.restore();
        if (mounted) await _reload();
      },
      onExpire: () => unawaited(discarded.purge()),
    );
    if (mounted) await _reload();
  }

  Future<void> _viewReceipt(int index) async {
    await showReceiptViewer(
      context,
      _receipts,
      store: _receiptStore,
      initialIndex: index,
    );
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final category = widget.store.categoryOf(_txn.categoryId);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header clears the status bar / display cutout in both themes.
          Padding(
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            child: SizedBox(
              height: DesignTokens.formAppBarHeight,
              child: Row(
                children: [
                  _barIcon(
                    key: const Key('entry-details-back'),
                    icon: AppIcons.back,
                    tooltip: 'Back',
                    colors: colors,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      'Transaction details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.title.copyWith(
                        fontSize: DesignTokens.formTitleSize,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  TopBarAction(
                    key: const Key('entry-details-edit'),
                    icon: AppIcons.edit,
                    tooltip: 'Edit',
                    onPressed: _openEditor,
                  ),
                  AppPopupMenu(
                    buttonBuilder: (context, open, toggle) => TopBarAction(
                      key: const Key('entry-details-more'),
                      icon: AppIcons.moreVertical,
                      tooltip: 'More',
                      onPressed: toggle,
                      open: open,
                    ),
                    items: [
                      PopupItem(
                        icon: AppIcons.share,
                        label: 'Share',
                        onTap: _share,
                      ),
                      if (!_income)
                        PopupItem(
                          icon: AppIcons.split,
                          label: 'Split',
                          onTap: _split,
                        ),
                      PopupItem(
                        icon: AppIcons.delete,
                        label: 'Delete transaction',
                        color: colors.expense,
                        dividerBefore: true,
                        onTap: _deleteEntry,
                      ),
                    ],
                  ),
                  // The last circle ends on the 20dp page edge, like the tabs.
                  const SizedBox(
                    width: Spacing.screen - TopBarTokens.actionInset,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                Spacing.screen,
                0,
                Spacing.screen,
                MediaQuery.paddingOf(context).bottom + Spacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _hero(colors, category),
                  const SizedBox(height: DesignTokens.detailsCardTop),
                  _detailsCard(colors, category),
                  if (!_income)
                    SplitWithSection(
                      store: widget.store,
                      txn: _txn,
                      onEdit: _split,
                      onOpenLoan: _openLoan,
                    ),
                  SmsOriginSection(
                    records: widget.store.capturesOf(_txn.id),
                    hidden: widget.store.hideBalance,
                    onWhatWasThis: _askWhatWasThis,
                  ),
                  const SizedBox(height: DesignTokens.detailsReceiptTop),
                  _receiptSection(colors),
                  const SizedBox(height: Spacing.xl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barIcon({
    required Key key,
    required IconData icon,
    required String tooltip,
    required AppColors colors,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: DesignTokens.menuDotsTap,
      height: DesignTokens.menuDotsTap,
      child: IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: DesignTokens.menuDotsTap,
          minHeight: DesignTokens.menuDotsTap,
        ),
        icon: Icon(icon, size: AppIconSize.nav, color: colors.textPrimary),
      ),
    );
  }

  Widget _hero(AppColors colors, Category category) {
    final tint = category.colorValue;
    final heroFill = Color.alphaBlend(
      tint.withValues(alpha: DesignTokens.detailsHeroTintAlpha),
      colors.card,
    );
    final heroGlyph = glyphColorOnTile(
      tint,
      heroFill,
      Theme.of(context).brightness,
    );
    final amountColor = _income ? colors.income : colors.textPrimary;
    final digits = AppType.editorAmount.copyWith(
      fontSize: DesignTokens.detailsHeroAmountSize,
      fontWeight: FontWeight.w700,
      color: amountColor,
    );
    return Column(
      children: [
        const SizedBox(height: DesignTokens.detailsHeroTop),
        Container(
          width: DesignTokens.detailsHeroTile,
          height: DesignTokens.detailsHeroTile,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: DesignTokens.detailsHeroTintAlpha),
            borderRadius: BorderRadius.circular(
              AppShape.of(context).tileAt(
                DesignTokens.detailsHeroTileRadius,
                DesignTokens.detailsHeroTile,
              ),
            ),
          ),
          child: CategoryIcon(
            category: category,
            size: DesignTokens.detailsHeroIcon,
            color: heroGlyph,
          ),
        ),
        const SizedBox(height: DesignTokens.detailsHeroCategoryGap),
        Text(
          category.name,
          style: AppType.title.copyWith(
            fontSize: DesignTokens.detailsHeroCategorySize,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: DesignTokens.detailsHeroAmountGap),
        // The same amount widget as Home and the rows: symbol, one space,
        // number; it scales down when long.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: EdgeInsets.only(
              left: symbolOverhang(
                displaySymbol(widget.store.currencySymbol),
                DesignTokens.detailsHeroAmountSize,
              ),
            ),
            child: MoneyText(
              key: const Key('details-amount'),
              value: _txn.amount,
              hidden: widget.store.hideBalance,
              digitsStyle: digits,
              symbol: displaySymbol(widget.store.currencySymbol),
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.detailsHeroCaptionGap),
        Text(
          '${dayStr(_txn.dateTime)} \u00B7 '
          '${TimeOfDay.fromDateTime(_txn.dateTime).format(context)}',
          style: AppType.body.copyWith(
            fontSize: DesignTokens.detailsHeroCaptionSize,
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }

  /// The ledger this entry belongs to, with a fallback for unknown ids.
  Ledger _ledgerOf(ExpenseStore store) {
    for (final ledger in store.ledgers()) {
      if (ledger.id == _txn.ledgerId) return ledger;
    }
    return store.currentLedger;
  }

  Widget _detailsCard(AppColors colors, Category category) {
    final store = widget.store;
    final note = _txn.note;
    final ledger = _ledgerOf(store);
    final project = store.projectOf(_txn.projectId);
    return FormGroupCard(
      children: [
        FormRow(
          iconWidget: CategoryIcon(
            category: category,
            size: DesignTokens.formRowIcon,
            color: colors.textSecondary,
          ),
          child: _valueRow('Category', category.name, colors),
        ),
        if (!_income && (_txn.merchant ?? '').isNotEmpty)
          FormRow(
            icon: AppIcons.merchant,
            child: _valueRow('Merchant', _txn.merchant!, colors),
          ),
        FormRow(
          icon: renderPaymentIcon(
            store.accountOf(_txn.effectiveAccountId).type,
          ),
          child: _valueRow(
            _income ? 'Received In' : 'Payment Method',
            store.accountName(_txn.effectiveAccountId),
            colors,
          ),
        ),
        FormRow(
          iconWidget: AccountIcon.forLedger(
            ledger,
            size: DesignTokens.formRowIcon,
          ),
          child: _valueRow('Account', ledger.name, colors),
        ),
        FormRow(
          icon: renderIcon(project.iconData),
          child: _valueRow('Event', project.name, colors),
        ),
        FormRow(
          icon: AppIcons.note,
          child: _valueRow(
            'Note',
            note.isEmpty ? 'No note' : note,
            colors,
            wrap: true,
          ),
        ),
      ],
    );
  }

  Widget _valueRow(
    String label,
    String value,
    AppColors colors, {
    bool wrap = false,
  }) {
    final muted = value.isEmpty || value == 'No note' || value == 'No event';
    return Row(
      crossAxisAlignment: wrap
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        // Wraps only at very large text, so the value keeps some room.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.4,
          ),
          child: Text(
            label,
            style: AppType.body.copyWith(
              fontSize: DesignTokens.formDetailLabelSize,
              color: colors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: DesignTokens.formRowGap),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: wrap ? null : 1,
            overflow: wrap ? null : TextOverflow.ellipsis,
            style: AppType.body.copyWith(
              fontSize: DesignTokens.formDetailLabelSize,
              fontWeight: FontWeight.w500,
              color: muted ? colors.textSecondary : colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _receiptSection(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReceiptHeading(
          empty: _receipts.isEmpty,
          menuKey: const Key('entry-receipt-options'),
          items: receiptMenu(
            colors,
            onAdd: _addReceipt,
            onReplace: _askAndReplace,
            onDelete: _deleteReceipt,
          ),
        ),
        const SizedBox(height: Spacing.md),
        if (_receipts.isEmpty)
          ReceiptSources(
            galleryKey: const Key('details-receipt-gallery'),
            cameraKey: const Key('details-receipt-camera'),
            onPick: _busy ? null : _addReceipt,
          )
        else
          ReceiptStrip(
            paths: _receipts,
            store: _receiptStore,
            onView: _viewReceipt,
            onRemove: _removeOne,
          ),
      ],
    );
  }

  Future<void> _askAndReplace() async {
    if (_receipts.isEmpty) return;
    var index = 0;
    if (_receipts.length > 1) {
      final picked = await showPopupChoice<int>(
        context: context,
        title: 'Choose receipt',
        items: [
          for (var i = 0; i < _receipts.length; i++)
            PopupItem(
              icon: AppIcons.image,
              label: 'Receipt ${i + 1}',
              onTap: () => Navigator.of(context).pop(i),
            ),
        ],
      );
      if (picked == null) return;
      index = picked;
    }
    await _chooseSource(run: (camera) => _replaceOne(index, camera: camera));
  }

  Future<void> _removeOne(int index) async {
    if (index < 0 || index >= _receipts.length) return;
    await _discard([_receipts[index]]);
  }
}
