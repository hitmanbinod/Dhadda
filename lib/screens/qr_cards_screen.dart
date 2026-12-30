// Part 3: QR cards: a pinned card on top and the rest in one list card; Add
// sits in the header. Everything reuses the Ledger/form
// surfaces and spacing; a card's image is only ever read from app storage.
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../qr_cards.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/group_widgets.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/popup_menu.dart';
import '../widgets/row_menu.dart';
import '../widgets/section_header.dart';
import '../widgets/top_bar_action.dart';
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
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => QrCardEditorScreen(store: widget.store),
      ),
    );
  }

  Future<void> _open(QrCard card) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => QrCardViewerScreen(card: card)),
    );
  }

  Future<void> _edit(QrCard card) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => QrCardEditorScreen(store: widget.store, card: card),
    ),
  );

  Future<void> _delete(QrCard card) async {
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete QR card',
      body: card.label,
    );
    if (ok && mounted) {
      await deleteQrCardWithUndo(context, widget.store, card);
    }
  }

  /// Edit, Pin or Unpin, Delete: the same three-dots menu on every card.
  Widget _cardMenu(QrCard card) {
    final colors = AppColors.of(context);
    return RowMenu(
      buttonKey: Key('qr-menu-${card.id}'),
      tooltip: 'More for ${card.label}',
      items: [
        PopupItem(
          itemKey: const Key('qr-card-edit'),
          icon: AppIcons.edit,
          label: 'Edit',
          onTap: () => _edit(card),
        ),
        PopupItem(
          itemKey: Key(card.isPinned ? 'qr-card-unpin' : 'qr-card-pin'),
          icon: AppIcons.pin,
          label: card.isPinned ? 'Unpin' : 'Pin',
          onTap: () => card.isPinned
              ? widget.store.unpinQrCard(card.id)
              : widget.store.pinQrCard(card.id),
        ),
        PopupItem(
          itemKey: const Key('qr-card-delete'),
          icon: AppIcons.delete,
          label: 'Delete',
          color: colors.expense,
          dividerBefore: true,
          onTap: () => _delete(card),
        ),
      ],
    );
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
          final pinned = cards.where((c) => c.isPinned).firstOrNull;
          final others = [
            for (final card in cards)
              if (card.id != pinned?.id) card,
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageTopBar(
                title: 'QR cards',
                scrollController: _scroll,
                actions: [
                  TopBarAction(
                    key: const Key('qr-add-card'),
                    icon: AppIcons.add,
                    tooltip: 'Add QR card',
                    onPressed: _add,
                  ),
                ],
              ),
              Expanded(
                child: cards.isEmpty
                    ? EmptyStateFill(
                        icon: AppIcons.qr,
                        title: 'No QR cards yet',
                        message: 'Cards you add for payments show here.',
                        actionLabel: 'Add QR card',
                        actionIcon: AppIcons.add,
                        onAction: _add,
                        bottomInset: Spacing.xl,
                      )
                    : SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.screen,
                        ).copyWith(top: Spacing.sm, bottom: Spacing.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (pinned != null) _pinnedCard(pinned),
                            if (others.isNotEmpty) ...[
                              if (pinned != null)
                                const SizedBox(height: Spacing.section),
                              SectionHeader(
                                pinned == null ? 'Cards' : 'Other cards',
                              ),
                              const SizedBox(height: Spacing.md),
                              _otherCards(others),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _pinnedCard(QrCard card) {
    final colors = AppColors.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.lg,
              Spacing.lg,
              0,
            ),
            child: Semantics(
              button: true,
              label: 'Open QR code for ${card.label}',
              child: ExcludeSemantics(
                child: InkWell(
                  key: Key('qr-pinned-${card.id}'),
                  onTap: () => _open(card),
                  borderRadius: AppShape.of(context).cornerRadius(Radii.card),
                  child: Container(
                    height: 220,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: DesignTokens.lightSurface,
                      borderRadius: AppShape.of(context).cornerRadius(Radii.card),
                    ),
                    child: QrImage(
                      path: card.imagePath,
                      width: 200,
                      height: 200,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: Spacing.lg),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Spacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.title.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${card.holder} · Pinned',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _cardMenu(card),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _otherCards(List<QrCard> cards) {
    return AppCard.rows(
      children: [for (final card in cards) _otherRow(card)],
    );
  }

  Widget _otherRow(QrCard card) {
    final colors = AppColors.of(context);
    return GroupRow(
      key: Key('qr-card-${card.id}'),
      mergeSemantics: false,
      onTap: () => _open(card),
      leading: Container(
        width: DesignTokens.lentSummaryTile,
        height: DesignTokens.lentSummaryTile,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.accent.withValues(
            alpha: DesignTokens.lentTileFillAlpha,
          ),
          borderRadius: BorderRadius.circular(
            AppShape.of(context).tileAt(Radii.icon, DesignTokens.lentSummaryTile),
          ),
        ),
        child: QrImage(
          path: card.imagePath,
          width: DesignTokens.lentSummaryIcon,
        ),
      ),
      title: card.label,
      subtitle: card.subtitle,
      trailing: _cardMenu(card),
    );
  }
}
