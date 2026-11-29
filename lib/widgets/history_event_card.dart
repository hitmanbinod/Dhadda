import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'amount_text.dart';
import 'app_card.dart';
import 'category_tile.dart';
import 'entry_actions.dart';
import 'popup_menu.dart';

/// Local History event-card grid. These are component metrics for this card
/// only: they are deliberately not shared tokens, so no other screen moves.
abstract final class _EventGrid {
  static const double cardRadius = 16;
  static const double headerPadTop = 12;
  static const double headerPadBottom = 12;
  static const double headerPadLeft = 16;
  // Button flush to the card edge: its 36dp target centres the ~4dp dots
  // 18dp in, so their visual right edge lands on the 16dp amount grid.
  static const double headerPadRight = 0;
  static const double tile = 36;
  static const double entryTile = 32;
  static const double gap = 12;
  static const double entryHeight = 56;
  // The panel is inset 8dp on each side; its 8dp inner padding then lines
  // entry content up with the header's 16dp left/right grid.
  static const double panelInset = 8;
  static const double panelRadius = 12;
  static const double panelPadY = 4;
  static const double entryPadX = 8;
  static const double amountGap = 12;
  static const double headerTitleSize = 17;
  static const double headerTitleTracking = -0.17; // -0.01em at 17sp
  static const double entryTitleSize = 14;
  static const double headerSubtitleSize = 13;
  static const double entrySubtitleSize = 12;
  static const double menuTap = 36;
  static const double menuIcon = 20;
  static const double calendarIcon = 20;
  static const double tintAlpha = 0.15;
}

/// Fill for the inset entries panel. Both halves come from the active theme's
/// existing surface roles: dark lifts one step up the surface-container ramp
/// (nudged toward surfaceVariant so the step reads on a phone screen against
/// the app's dark card tone); light is only a whisper of surfaceVariant over
/// the white card, never a grey block.
Color _entriesPanelColor(BuildContext context, AppColors colors) {
  final scheme = Theme.of(context).colorScheme;
  return switch (scheme.brightness) {
    Brightness.dark => Color.lerp(
          scheme.surfaceContainerHighest,
          // ignore: deprecated_member_use — the requested low-blend surface role.
          scheme.surfaceVariant,
          0.4,
        )!,
    Brightness.light => Color.lerp(
          colors.card,
          // ignore: deprecated_member_use — the requested low-blend surface role.
          scheme.surfaceVariant,
          0.06,
        )!,
  };
}

/// The History event card: one 16dp card with a header (calendar tile, name,
/// count/spent, three-dot menu) and its entries on a single 36dp grid.
///
/// Tapping the header expands/collapses; tapping the three-dot button never
/// does. The menu is the shared [AppPopupPanel]/[PopupMenuRow] surface, so it
/// keeps the app's 48dp rows, 16dp padding, 20dp icons and 12dp gap.
class HistoryEventCard extends StatefulWidget {
  final ExpenseStore store;
  final Project project;

  /// This event's entries, newest first (already filtered by the caller).
  final List<Txn> txns;
  final bool initiallyExpanded;

  final VoidCallback onEdit;
  final VoidCallback onShare;
  final VoidCallback onDelete;

  const HistoryEventCard({
    super.key,
    required this.store,
    required this.project,
    required this.txns,
    this.initiallyExpanded = true,
    required this.onEdit,
    required this.onShare,
    required this.onDelete,
  });

  @override
  State<HistoryEventCard> createState() => _HistoryEventCardState();
}

class _HistoryEventCardState extends State<HistoryEventCard> {
  late bool _expanded = widget.initiallyExpanded;
  final AppPopupMenuController _menu = AppPopupMenuController();

  @override
  void dispose() {
    _menu.close();
    super.dispose();
  }

  void _toggle() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final p = widget.project;
    final spent = widget.txns.fold(
      0.0,
      (sum, t) => t.isExpense ? sum + t.amount : sum,
    );

    return GestureDetector(
      // Long-press anywhere on the card opens the same menu as the button.
      onLongPress: _menu.open,
      behavior: HitTestBehavior.opaque,
      child: AppCard(
        key: ValueKey('event-card-${p.id}'),
        radius: BorderRadius.circular(_EventGrid.cardRadius),
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(colors, p, spent),
            AnimatedSize(
              duration: Motion.of(context, Motion.base),
              curve: Motion.ease,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Container(
                      margin: const EdgeInsets.fromLTRB(
                        _EventGrid.panelInset,
                        0,
                        _EventGrid.panelInset,
                        _EventGrid.panelInset,
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: _EventGrid.panelPadY,
                      ),
                      decoration: BoxDecoration(
                        color: _entriesPanelColor(context, colors),
                        borderRadius: BorderRadius.circular(
                          _EventGrid.panelRadius,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final t in widget.txns) _entry(colors, t),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(AppColors colors, Project p, double spent) {
    // The calendar tile keeps the app's teal accent, not the event's own
    // colour: the event tint belongs to the entry tiles below.
    final tint = colors.accent;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: _toggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _EventGrid.headerPadLeft,
                _EventGrid.headerPadTop,
                0,
                _EventGrid.headerPadBottom,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: _EventGrid.tile,
                    height: _EventGrid.tile,
                    child: Center(
                      child: Container(
                        width: _EventGrid.tile,
                        height: _EventGrid.tile,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: _EventGrid.tintAlpha),
                          borderRadius: Radii.iconRadius,
                        ),
                        child: Icon(
                          Icons.calendar_month_outlined,
                          color: tint,
                          size: _EventGrid.calendarIcon,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _EventGrid.gap),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          key: ValueKey('event-title-${p.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.title.copyWith(
                            fontSize: _EventGrid.headerTitleSize,
                            fontWeight: FontWeight.w600,
                            letterSpacing: _EventGrid.headerTitleTracking,
                            color: colors.textPrimary,
                            shadows: const <Shadow>[],
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.txns.length} entries · '
                          'Spent ${money(spent)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.caption.copyWith(
                            fontSize: _EventGrid.headerSubtitleSize,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: _EventGrid.headerPadRight),
          child: AppPopupMenu(
            controller: _menu,
            buttonKey: ValueKey('event-menu-${p.id}'),
            tooltip: 'Event options',
            icon: Icons.more_vert,
            iconSize: _EventGrid.menuIcon,
            tapSize: _EventGrid.menuTap,
            buttonBuilder: (context, open, toggle) => Semantics(
              container: true,
              label: 'Event options',
              button: true,
              child: IconButton(
                key: ValueKey('event-menu-${p.id}'),
                tooltip: 'Event options',
                onPressed: toggle,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: _EventGrid.menuTap,
                  height: _EventGrid.menuTap,
                ),
                style: IconButton.styleFrom(
                  minimumSize: const Size(
                    _EventGrid.menuTap,
                    _EventGrid.menuTap,
                  ),
                  shape: const CircleBorder(),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                iconSize: _EventGrid.menuIcon,
                icon: Icon(
                  Icons.more_vert,
                  size: _EventGrid.menuIcon,
                  color: colors.textSecondary,
                ),
              ),
            ),
            items: [
              PopupItem(
                icon: Icons.edit_outlined,
                label: 'Edit',
                onTap: widget.onEdit,
              ),
              PopupItem(
                icon: Icons.share,
                label: 'Share',
                onTap: widget.onShare,
              ),
              PopupItem(
                icon: Icons.delete_outline,
                label: 'Delete',
                color: colors.expense,
                onTap: widget.onDelete,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _entry(AppColors colors, Txn t) {
    final category = widget.store.categoryOf(t.categoryId);
    final title = t.note.isEmpty ? category.name : t.note;
    final subtitle =
        '${appDayShort(t.dateTime)} · ${category.name} · ${_modeLabel(t.mode)}';
    return InkWell(
      onTap: () => showEntryActions(context, widget.store, t),
      child: SizedBox(
        height: _EventGrid.entryHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _EventGrid.entryPadX,
          ),
          child: Row(
            children: [
              SizedBox(
                width: _EventGrid.tile,
                height: _EventGrid.tile,
                child: Center(
                  child: CategoryTile(
                    category: category,
                    size: _EventGrid.entryTile,
                  ),
                ),
              ),
              const SizedBox(width: _EventGrid.gap),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      key: ValueKey('event-entry-title-${t.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: _EventGrid.entryTitleSize,
                        fontWeight: FontWeight.w400,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        fontSize: _EventGrid.entrySubtitleSize,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _EventGrid.amountGap),
              AmountText(
                t.amount,
                key: ValueKey('event-entry-amount-${t.id}'),
                type: t.type,
                textAlign: TextAlign.right,
                style: AppType.amount.copyWith(
                  fontSize: _EventGrid.entryTitleSize,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _modeLabel(String mode) => switch (mode) {
  'cash' => 'Cash',
  'bank' => 'Bank',
  'card' => 'Card',
  'ewallet' || 'wallet' => 'E-wallet',
  _ => 'Cash',
};
