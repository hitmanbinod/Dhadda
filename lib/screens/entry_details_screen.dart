import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../format.dart';
import '../receipts.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/delete.dart';
import '../widgets/form/form.dart';
import '../widgets/payment_icon.dart';
import '../widgets/popup_menu.dart';
import '../widgets/receipt_viewer.dart';
import 'add_screen.dart';

/// Read-only detail view for one entry. Edit pushes the shared form; Delete
/// uses the existing Undo snackbar. Receipts are app-private files keyed by
/// the entry id, so they are loaded here rather than stored on [Txn].
class EntryDetailsScreen extends StatefulWidget {
  const EntryDetailsScreen({
    super.key,
    required this.store,
    required this.txn,
  });

  final ExpenseStore store;
  final Txn txn;

  @override
  State<EntryDetailsScreen> createState() => _EntryDetailsScreenState();
}

class _EntryDetailsScreenState extends State<EntryDetailsScreen> {
  late Txn _txn;
  ReceiptStore? _receiptStore;
  List<String> _receipts = const [];
  int _page = 0;
  bool _busy = false;

  final PageController _pages = PageController();

  @override
  void initState() {
    super.initState();
    _txn = widget.txn;
    _reload();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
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
      if (_page >= paths.length) _page = 0;
    });
  }

  File _file(String path) => File(
        isCapturedReceiptPath(path)
            ? path
            : p.join(_receiptStore!.root.path, path),
      );

  // ---------- actions ----------

  Future<void> _openEditor() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddScreen(
          onSaved: () {},
          txn: _txn,
          initialReceipts: _receipts,
        ),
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Coming soon')),
    );
  }

  Future<void> _chooseSource({
    required Future<void> Function(bool camera) run,
  }) async {
    await showPopupChooser(
      context,
      items: [
        PopupItem(
          icon: Icons.photo_camera_outlined,
          label: 'Camera',
          onTap: () => run(true),
        ),
        PopupItem(
          icon: Icons.image_outlined,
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
      one = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } else {
      one = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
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

  Future<void> _replaceReceipt(bool camera) async {
    setState(() => _busy = true);
    try {
      final added = await _capture(camera: camera);
      if (added.isEmpty || !mounted) return;
      final store = _receiptStore ?? await ReceiptStore.create();
      await store.removeEntry(_txn.id);
      await store.attach(_txn.id, added);
      setState(() => _page = 0);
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
    if (!mounted) return;
    setState(() => _page = 0);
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
          SizedBox(
            height: DesignTokens.formAppBarHeight,
            child: Row(
              children: [
                _barIcon(
                  key: const Key('entry-details-back'),
                  icon: Icons.arrow_back,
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
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit',
                  colors: colors,
                  onTap: _openEditor,
                ),
                AppPopupMenu(
                  buttonKey: const Key('entry-details-more'),
                  items: [
                    PopupItem(
                      icon: Icons.share,
                      label: 'Share',
                      onTap: _soon,
                    ),
                    PopupItem(
                      icon: Icons.call_split,
                      label: 'Split expense',
                      tag: 'Soon',
                      onTap: _soon,
                    ),
                    PopupItem(
                      icon: Icons.delete_outline,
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
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.screen,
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
        icon: Icon(
          icon,
          size: DesignTokens.detailsAppBarIcon,
          color: colors.textPrimary,
        ),
      ),
    );
  }

  Widget _hero(AppColors colors, Category category) {
    final tint = category.colorValue;
    final amountColor = _income ? colors.income : colors.expense;
    final sign = _income ? '+' : '\u2212';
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
          child: Icon(
            category.iconData,
            size: DesignTokens.detailsHeroIcon,
            color: tint,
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
          label: '$sign ${money(_txn.amount, widget.store.currencySymbol)}',
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(text: '$sign ', style: digits),
                    TextSpan(
                      text: '${displaySymbol(widget.store.currencySymbol)} ',
                      style: digits.copyWith(
                        fontSize: (digits.fontSize ?? 16) *
                            DesignTokens.formAmountSymbolScale,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    TextSpan(
                      text: moneyNumber(_txn.amount),
                      style: digits.copyWith(fontFeatures: AppType.tabular),
                    ),
                  ],
                ),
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
  String _ledgerName(ExpenseStore store) {
    for (final ledger in store.ledgers()) {
      if (ledger.id == _txn.ledgerId) return ledger.name;
    }
    return store.currentLedger.name;
  }

  Widget _detailsCard(AppColors colors, Category category) {
    final store = widget.store;
    final note = _txn.note;
    return FormGroupCard(
      children: [
        FormRow(
          icon: category.iconData,
          child: _valueRow('Category', category.name, colors),
        ),
        FormRow(
          icon: Icons.account_balance_outlined,
          child: _valueRow('Account', _ledgerName(store), colors),
        ),
        FormRow(
          icon: paymentIconForType(
            store.accountOf(_txn.effectiveAccountId).type,
          ),
          child: _valueRow(
            'Payment',
            store.accountName(_txn.effectiveAccountId),
            colors,
          ),
        ),
        FormRow(
          icon: Icons.event_outlined,
          child: _valueRow(
            'Event',
            store.projectOf(_txn.projectId).name,
            colors,
          ),
        ),
        FormRow(
          icon: Icons.notes_outlined,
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
      crossAxisAlignment:
          wrap ? CrossAxisAlignment.start : CrossAxisAlignment.center,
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
        icon: Icons.add_a_photo_outlined,
        label: 'Add receipt',
        onTap: () => _chooseSource(run: _addReceipt),
      ),
    ];
    if (_receipts.isNotEmpty) {
      items.add(
        PopupItem(
          icon: Icons.swap_horiz,
          label: 'Replace receipt',
          onTap: () => _chooseSource(run: _replaceReceipt),
        ),
      );
      items.add(
        PopupItem(
          icon: Icons.delete_outline,
          label: 'Delete receipt',
          color: colors.expense,
          dividerBefore: true,
          onTap: _deleteReceipt,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Receipt',
                  style: AppType.title.copyWith(
                    fontSize: DesignTokens.formTitleSize,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
            AppPopupMenu(
              buttonKey: const Key('entry-receipt-options'),
              tooltip: 'Receipt options',
              icon: Icons.more_horiz,
              iconSize: DesignTokens.detailsReceiptMoreIcon,
              items: items,
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        _receipts.isEmpty ? _emptyReceipt(colors) : _receiptPreview(colors),
      ],
    );
  }

  Widget _emptyReceipt(AppColors colors) {
    return AppCard(
      child: SizedBox(
        height: DesignTokens.detailsReceiptEmptyHeight,
        child: Row(
          children: [
            Icon(
              Icons.attach_file,
              size: DesignTokens.formReceiptIconSize,
              color: colors.textSecondary,
            ),
            const SizedBox(width: DesignTokens.formRowGap),
            Expanded(
              child: InkWell(
                onTap: () => _chooseSource(run: _addReceipt),
                child: Text(
                  'Add receipt',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.formReceiptLabelSize,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
            _miniIcon(
              colors,
              Icons.image_outlined,
              'Gallery',
              () => _addReceipt(false),
            ),
            _miniIcon(
              colors,
              Icons.photo_camera_outlined,
              'Camera',
              () => _addReceipt(true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniIcon(
    AppColors colors,
    IconData icon,
    String tooltip,
    VoidCallback onTap,
  ) {
    return SizedBox(
      width: DesignTokens.formReceiptTap,
      height: DesignTokens.formReceiptTap,
      child: IconButton(
        tooltip: tooltip,
        onPressed: _busy ? null : onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: DesignTokens.formReceiptTap,
          minHeight: DesignTokens.formReceiptTap,
        ),
        icon: Icon(
          icon,
          size: DesignTokens.formReceiptIconSize,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  Widget _receiptPreview(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: DesignTokens.detailsReceiptPreviewHeight,
          child: AppCard(
            color: colors.field,
            padding: const EdgeInsets.all(Spacing.sm),
            onTap: () => _viewReceipt(_page),
            child: PageView.builder(
              controller: _pages,
              itemCount: _receipts.length,
              onPageChanged: (index) => setState(() => _page = index),
              itemBuilder: (context, index) => Image.file(
                _file(_receipts[index]),
                fit: BoxFit.contain,
                cacheWidth: 512,
              ),
            ),
          ),
        ),
        if (_receipts.length > 1) ...[
          const SizedBox(height: DesignTokens.detailsReceiptDotGap),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _receipts.length; i++)
                Container(
                  width: DesignTokens.detailsReceiptDotSize,
                  height: DesignTokens.detailsReceiptDotSize,
                  margin: EdgeInsets.symmetric(
                    horizontal: DesignTokens.detailsReceiptDotSize / 2,
                  ),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == _page
                        ? colors.textPrimary
                        : colors.textPrimary.withValues(alpha: 0.25),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
