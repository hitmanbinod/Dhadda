// Part 3: QR cards — a pinned card on top, the rest in one list card, and a
// quiet Add button pinned at the bottom. Everything reuses the Ledger/form
// surfaces and spacing; a card's image is only ever read from app storage.
import 'package:flutter/material.dart';
import '../theme/app_spacing.dart';
import '../theme/app_icons.dart';

import '../qr_cards.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/popup_menu.dart';
import '../widgets/qr_image.dart';
import 'qr_card_editor_screen.dart';
import 'qr_card_viewer_screen.dart';
import '../widgets/delete.dart';

class QrCardsScreen extends StatefulWidget {
  final ExpenseStore store;

  const QrCardsScreen({super.key, required this.store});

  @override
  State<QrCardsScreen> createState() => _QrCardsScreenState();
}

class _QrCardsScreenState extends State<QrCardsScreen> {
  Future<void> _add() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => QrCardEditorScreen(store: widget.store),
      ),
    );
  }

  Future<void> _open(QrCard card) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => QrCardViewerScreen(card: card),
      ),
    );
  }

  Future<void> _menu(QrCard card) async {
    final colors = AppColors.of(context);
    final choice = await showPopupChoice<String>(
      context: context,
      items: [
        PopupItem(
          itemKey: const Key('qr-card-edit'),
          icon: AppIcons.edit,
          label: 'Edit',
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        PopupItem(
          itemKey: const Key('qr-card-delete'),
          icon: AppIcons.delete,
          label: 'Delete',
          color: colors.expense,
          onTap: () => Navigator.of(context).pop('delete'),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => QrCardEditorScreen(store: widget.store, card: card),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete QR card?'),
        content: Text(card.label),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await deleteQrCardWithUndo(context, widget.store, card);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final cards = [...widget.store.qrCards]
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          QrCard? pinned;
          for (final card in cards) {
            if (card.isPinned) {
              pinned = card;
              break;
            }
          }
          pinned ??= cards.isEmpty ? null : cards.first;
          final others = [
            for (final card in cards)
              if (card.id != pinned?.id) card,
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
                child: SizedBox(
                  height: DesignTokens.formAppBarHeight,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).pop(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: DesignTokens.formBackTap,
                          minHeight: DesignTokens.formBackTap,
                        ),
                        icon: Icon(
                          AppIcons.back,
                          size: DesignTokens.navIcon,
                          color: colors.textPrimary,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'QR cards',
                          style: AppType.title.copyWith(
                            fontSize: DesignTokens.formTitleSize,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(height: 1, color: colors.hairline),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.screen,
                  ).copyWith(top: Spacing.sm, bottom: Spacing.xl),
                  child: cards.isEmpty
                      ? const Center(
                          child: EmptyState(
                            icon: AppIcons.qr,
                            title: 'No QR cards yet',
                            message: 'Cards you add for payments show here.',
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _pinnedCard(pinned!),
                            if (others.isNotEmpty) ...[
                              const SizedBox(height: Spacing.section),
                              Text(
                                'Other cards',
                                style: AppType.caption.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.headingToCard),
                              _otherCards(others),
                            ],
                          ],
                        ),
                ),
              ),
              _addBar(colors),
            ],
          );
        },
      ),
    );
  }

  Widget _pinnedCard(QrCard card) {
    final colors = AppColors.of(context);
    return AppCard(
      child: InkWell(
        key: Key('qr-pinned-${card.id}'),
        onTap: () => _open(card),
        onLongPress: () => _menu(card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.push_pin_outlined,
                  size: DesignTokens.lentSummaryIcon,
                  color: colors.accent,
                ),
                const SizedBox(width: Spacing.xs),
                Text(
                  'Pinned',
                  style: AppType.caption.copyWith(color: colors.accent),
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            Container(
              height: 220,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: DesignTokens.lightSurface,
                borderRadius: Radii.cardRadius,
              ),
              child: QrImage(
                path: card.imagePath,
                width: 200,
                height: 200,
              ),
            ),
            const SizedBox(height: Spacing.md),
            Text(
              card.label,
              style: AppType.title.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(height: 2),
            Text(
              card.subtitle,
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _otherCards(List<QrCard> cards) {
    final colors = AppColors.of(context);
    return AppCard.group(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) Divider(height: 1, color: colors.hairline),
          _otherRow(cards[i]),
        ],
      ],
    );
  }

  Widget _otherRow(QrCard card) {
    final colors = AppColors.of(context);
    return InkWell(
      key: Key('qr-card-${card.id}'),
      onTap: () => _open(card),
      onLongPress: () => _menu(card),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Row(
          children: [
            Container(
              width: DesignTokens.lentSummaryTile,
              height: DesignTokens.lentSummaryTile,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.accent.withValues(
                  alpha: DesignTokens.lentTileFillAlpha,
                ),
                borderRadius: Radii.iconRadius,
              ),
              child: QrImage(path: card.imagePath, width: DesignTokens.lentSummaryIcon),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    card.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.sm),
            IconButton(
              key: Key('qr-pin-${card.id}'),
              tooltip: 'Pin this card',
              onPressed: () => widget.store.pinQrCard(card.id),
              icon: Icon(
                Icons.push_pin_outlined,
                size: 20,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addBar(AppColors colors) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        DesignTokens.formSaveSideMargin,
        DesignTokens.formSaveTopGap,
        DesignTokens.formSaveSideMargin,
        bottom > 0 ? bottom : DesignTokens.formSaveBottomGap,
      ),
      child: SizedBox(
        width: double.infinity,
        height: DesignTokens.formSaveHeight,
        child: FilledButton.tonal(
          key: const Key('qr-add-card'),
          onPressed: _add,
          style: FilledButton.styleFrom(
            backgroundColor: colors.accent.withValues(alpha: 0.14),
            foregroundColor: colors.accent,
            minimumSize: Size.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignTokens.formSaveRadius),
            ),
            textStyle: AppType.body.copyWith(
              fontSize: DesignTokens.formSaveLabelSize,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: const Text('Add QR card'),
        ),
      ),
    );
  }
}
