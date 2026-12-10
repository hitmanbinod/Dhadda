import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../format.dart';
import '../receipts.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_icon.dart';
import '../widgets/category_icon.dart';
import '../widgets/delete.dart';
import '../widgets/form/form.dart';
import '../widgets/popup_menu.dart';
import '../widgets/receipt_viewer.dart';
import 'add_screen.dart';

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
  final Map<String, Future<Uint8List?>> _thumbFutures = {};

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
    final messenger = ScaffoldMessenger.of(context);
    final txn = _txn;
    Navigator.of(context).pop();
    await widget.store.deleteTransaction(txn.id);
    showDeletedSnack(widget.store, txn, messenger);
  }

  void _soon() {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Coming soon')));
  }

  Future<void> _chooseSource({
    required Future<void> Function(bool camera) run,
  }) async {
    await showPopupChooser(
      context,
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
      await store.attach(_txn.id, added);
      await _reload();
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
      _thumbFutures.remove(old);
      await store.attach(_txn.id, added);
      await _reload();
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
    final store = _receiptStore ?? await ReceiptStore.create();
    await store.removeEntry(_txn.id);
    _thumbFutures.clear();
    if (!mounted) return;
    await _reload();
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
                      _income ? 'Income details' : 'Expense details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.title.copyWith(
                        fontSize: DesignTokens.formTitleSize,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  _barIcon(
                    key: const Key('entry-details-edit'),
                    icon: AppIcons.edit,
                    tooltip: 'Edit',
                    colors: colors,
                    onTap: _openEditor,
                  ),
                  AppPopupMenu(
                    buttonKey: const Key('entry-details-more'),
                    items: [
                      PopupItem(
                        icon: AppIcons.share,
                        label: 'Share',
                        onTap: _soon,
                      ),
                      PopupItem(
                        icon: AppIcons.split,
                        label: 'Split expense',
                        tag: 'Soon',
                        onTap: _soon,
                      ),
                      PopupItem(
                        icon: AppIcons.delete,
                        label: 'Delete expense',
                        color: colors.expense,
                        dividerBefore: true,
                        onTap: _deleteEntry,
                      ),
                    ],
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
    final amountColor = _income ? colors.income : colors.expense;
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
              DesignTokens.detailsHeroTileRadius,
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
        Semantics(
          label: money(_txn.amount, widget.store.currencySymbol),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AmountDigits(
                symbol: displaySymbol(widget.store.currencySymbol),
                value: _txn.amount.toStringAsFixed(
                  _txn.amount.truncateToDouble() == _txn.amount ? 0 : 2,
                ),
                style: digits,
              ),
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
        Text(
          label,
          style: AppType.body.copyWith(
            fontSize: DesignTokens.formDetailLabelSize,
            color: colors.textSecondary,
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
    final items = <PopupItem>[
      PopupItem(
        icon: AppIcons.addPhoto,
        label: 'Add receipt',
        onTap: () => _chooseSource(run: _addReceipt),
      ),
    ];
    if (_receipts.isNotEmpty) {
      items.addAll([
        PopupItem(
          icon: Icons.swap_horiz,
          label: 'Replace receipt',
          onTap: _askAndReplace,
        ),
        PopupItem(
          icon: AppIcons.delete,
          label: 'Delete receipt',
          color: colors.expense,
          dividerBefore: true,
          onTap: _deleteReceipt,
        ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppPopupMenu(
              buttonKey: const Key('entry-receipt-options'),
              tooltip: 'Receipt options',
              icon: AppIcons.moreHorizontal,
              iconSize: DesignTokens.detailsReceiptMoreIcon,
              alignLeft: true,
              items: items,
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Semantics(
                header: true,
                child: RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'Receipt',
                        style: AppType.title.copyWith(
                          fontSize: DesignTokens.formTitleSize,
                          color: colors.textPrimary,
                        ),
                      ),
                      if (_receipts.isEmpty)
                        TextSpan(
                          text: ' optional',
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.sm),
        if (_receipts.isEmpty)
          _emptyReceipt(colors)
        else
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _receipts.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: DesignTokens.formReceiptThumbGap),
              itemBuilder: (context, i) => _thumb(colors, _receipts[i], i),
            ),
          ),
      ],
    );
  }

  Widget _emptyReceipt(AppColors colors) {
    return Row(
      children: [
        Expanded(
          child: _sourceTile(
            colors,
            'Gallery',
            AppIcons.image,
            false,
            const Key('details-receipt-gallery'),
          ),
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: _sourceTile(
            colors,
            'Camera',
            AppIcons.camera,
            true,
            const Key('details-receipt-camera'),
          ),
        ),
      ],
    );
  }

  Widget _sourceTile(
    AppColors colors,
    String label,
    IconData icon,
    bool camera,
    Key key,
  ) {
    return SizedBox(
      height: DesignTokens.formPaymentTileHeight,
      child: ChoiceTile(
        key: key,
        label: label,
        icon: icon,
        selected: false,
        radius: DesignTokens.formPaymentTileRadius,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs,
          vertical: Spacing.xs,
        ),
        onTap: _busy ? null : () => _addReceipt(camera),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: DesignTokens.formPaymentIconSize,
              color: colors.textPrimary,
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumb(AppColors colors, String path, int index) {
    final future = _thumbFutures.putIfAbsent(
      path,
      () => ReceiptThumbCache.load(path, store: _receiptStore),
    );
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _viewReceipt(index),
              child: FutureBuilder<Uint8List?>(
                future: future,
                builder: (context, snap) {
                  final radius = BorderRadius.circular(12);
                  if (snap.hasData && snap.data != null) {
                    return ClipRRect(
                      borderRadius: radius,
                      child: Image.memory(
                        snap.data!,
                        width: 84,
                        height: 84,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.low,
                      ),
                    );
                  }
                  return Container(
                    decoration: BoxDecoration(
                      color: colors.field,
                      borderRadius: radius,
                      border: Border.all(color: colors.cardBorder),
                    ),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              onTap: () => _removeOne(index),
              child: Container(
                width: DesignTokens.formReceiptRemoveSize,
                height: DesignTokens.formReceiptRemoveSize,
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? colors.shadow.withValues(alpha: 0.6)
                      : colors.card.withValues(alpha: 0.95),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  AppIcons.close,
                  size: DesignTokens.formReceiptRemoveSize - Spacing.sm,
                  color: colors.expense,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _askAndReplace() async {
    if (_receipts.isEmpty) return;
    var index = 0;
    if (_receipts.length > 1) {
      final picked = await showPopupChoice<int>(
        context: context,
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
    final path = _receipts[index];
    final store = _receiptStore ?? await ReceiptStore.create();
    if (isCapturedReceiptPath(path)) {
      await cleanupCapturedPaths([path]);
    } else {
      await store.removeOne(path);
    }
    _thumbFutures.remove(path);
    await _reload();
  }
}
