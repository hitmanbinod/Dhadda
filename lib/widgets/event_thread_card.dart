import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../history_selection.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'amount_text.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'category_tile.dart';
import 'entry_actions.dart';
import 'popup_menu.dart';
import 'selection_fill.dart';

/// One event as a thread: the event is the "post", its entries are the
/// "replies". Shared by the History event card and the Home Events section so
/// both screens show the same grid, tile column and connector line.
///
/// Metrics are local to this component: no shared token or [AppSpacing]
/// value is changed by this card.
abstract final class _ThreadGrid {
  static const double tile = AppIconTileSize.medium;
  static const double headerHeight = 64;
  static const double gap = 12;
  static const double entryHeight = 60;
  static const double entryPadX = 16;
  static const double tileGap = 4;
  static const double bottomPad = 8;
  static const double headerTitleSize = 17;
  static const double entryTitleSize = 14;
  static const double headerSubtitleSize = 13;
  static const double headerTotalSize = 15;
  static const double entrySubtitleSize = 12;

  /// Centre of the header tile column, measured from the card's left edge.
  static const double lineX = entryPadX + tile / 2;
}

/// The colour default stored for an event that has never been given one.
/// Together with a zero icon it marks "no saved values", so the tile falls
/// back to the calendar glyph and the active accent.
const int kUnsetProjectColor = 0xFF009688;

/// Vertical connector segments, measured in card-local dp. Each segment is
/// drawn strictly in a gap: four dp below one tile and four dp above the next.
@visibleForTesting
class EventThreadLine {
  const EventThreadLine(this.count);

  final int count;

  /// Tile top/bottom of row [i], with row 0 immediately below the header.
  static double tileTop(int i) =>
      _ThreadGrid.headerHeight +
      i * _ThreadGrid.entryHeight +
      (_ThreadGrid.entryHeight - _ThreadGrid.tile) / 2;

  static double tileBottom(int i) => tileTop(i) + _ThreadGrid.tile;

  static const double headerTileBottom =
      (_ThreadGrid.headerHeight + _ThreadGrid.tile) / 2;

  /// The line is absent when collapsed (count == 0) and stops at the last
  /// entry tile — there is never a segment below it.
  List<({double top, double bottom})> get segments {
    if (count <= 0) return const <({double top, double bottom})>[];
    final result = <({double top, double bottom})>[
      (
        top: headerTileBottom + _ThreadGrid.tileGap,
        bottom: tileTop(0) - _ThreadGrid.tileGap,
      ),
    ];
    for (var i = 1; i < count; i++) {
      result.add((
        top: tileBottom(i - 1) + _ThreadGrid.tileGap,
        bottom: tileTop(i) - _ThreadGrid.tileGap,
      ));
    }
    return result;
  }
}

/// Solid, rounded 2dp thread strokes. Kept public so geometry can be checked
/// without rasterising the card.
@visibleForTesting
class EventThreadLinePainter extends CustomPainter {
  const EventThreadLinePainter({required this.segments, required this.color});

  final List<({double top, double bottom})> segments;
  final Color color;

  /// Centre of the shared tile column, in card-local dp.
  static const double x = _ThreadGrid.lineX;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final s in segments) {
      canvas.drawLine(
        Offset(_ThreadGrid.lineX, s.top),
        Offset(_ThreadGrid.lineX, s.bottom),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant EventThreadLinePainter old) =>
      old.color != color || old.segments.length != segments.length;
}

/// One event card used by both History and Home. Expansion is owned by the
/// caller; this widget only paints it and reports header taps through
/// [onToggle]. The header shows the date span, entry count and the event's
/// total. With [showMenu], a long-press opens Edit / Share / Delete.
class EventThreadCard extends StatefulWidget {
  const EventThreadCard({
    super.key,
    required this.store,
    required this.project,
    required this.txns,
    required this.expanded,
    required this.onToggle,
    this.showMenu = false,
    this.onEdit,
    this.onShare,
    this.onDelete,
    this.selection,
  }) : assert(
         !showMenu || (onEdit != null && onShare != null && onDelete != null),
         'menu actions are required when showMenu is true',
       );

  final ExpenseStore store;
  final Project project;

  /// This event's entries, newest first (already filtered by the caller).
  final List<Txn> txns;
  final bool expanded;
  final VoidCallback onToggle;
  final bool showMenu;
  final VoidCallback? onEdit;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  /// Makes entries selectable (History): holding one selects it, and only the
  /// header, not the whole card, opens the menu on a long press.
  final HistorySelection? selection;

  @override
  State<EventThreadCard> createState() => _EventThreadCardState();
}

class _EventThreadCardState extends State<EventThreadCard> {
  final AppPopupMenuController _menu = AppPopupMenuController();

  @override
  void dispose() {
    _menu.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dark = Theme.of(context).colorScheme.brightness == Brightness.dark;
    final p = widget.project;

    final tint = p.color == 0 || p.color == kUnsetProjectColor
        ? colors.accent
        : p.colorValue;

    // The saved event colour stays the tile tint; the glyph only lifts when
    // it would sit below 3:1 on that tint.
    final iconColor = glyphColorOnTile(
      tint,
      AppIconTile.fillOf(
        context,
        style: AppIconTiles.medium,
        tint: tint,
        alwaysFilled: true,
      ),
      Theme.of(context).brightness,
    );
    // Solid blends: the thread is a tinted surface, not a translucent layer.
    final lineColor = Color.alphaBlend(
      tint.withValues(alpha: dark ? 0.35 : 0.25),
      colors.card,
    );

    return GestureDetector(
      // Long-press anywhere on the card opens the event menu. There is no
      // visible button: the header's right edge carries the event total.
      // With selectable entries only the header does (see [_menuAnchor]).
      onLongPressStart: widget.showMenu && widget.selection == null
          ? _openMenu
          : null,
      behavior: HitTestBehavior.opaque,
      child: AppCard(
        key: ValueKey('event-card-${p.id}'),
        padding: EdgeInsets.zero,
        child: Stack(
          children: [
            if (widget.expanded && widget.txns.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: EventThreadLinePainter(
                      segments: EventThreadLine(widget.txns.length).segments,
                      color: lineColor,
                    ),
                  ),
                ),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _menuAnchor(
                  colors,
                  _header(
                    colors,
                    p,
                    icon: renderIcon(p.iconData),
                    tint: tint,
                    iconColor: iconColor,
                  ),
                ),
                AnimatedSize(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.ease,
                  alignment: Alignment.topCenter,
                  child: widget.expanded
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < widget.txns.length; i++)
                              _selectable(
                                colors,
                                widget.txns[i],
                                i == 0 ? null : widget.txns[i - 1],
                              ),
                            if (widget.txns.isNotEmpty)
                              const SizedBox(height: _ThreadGrid.bottomPad),
                          ],
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The menu opens at the finger. A semantics long press has no position
  /// (Flutter reports the origin), so it falls back to the header anchor.
  void _openMenu(LongPressStartDetails details) {
    Haptics.tap();
    final at = details.globalPosition;
    _menu.open(globalPosition: at == Offset.zero ? null : at);
  }

  /// With [EventThreadCard.showMenu], the header is the menu's anchor: the
  /// popup opens below it, or above it when the space under the header (down
  /// to the floating nav bar) is too short.
  Widget _menuAnchor(AppColors colors, Widget header) {
    if (!widget.showMenu) return header;
    final p = widget.project;
    return Semantics(
      onLongPressHint: 'Event options',
      child: AppPopupMenu(
        controller: _menu,
        buttonKey: ValueKey('event-menu-${p.id}'),
        tooltip: 'Event options',
        buttonBuilder: (context, open, toggle) => widget.selection == null
            ? header
            : GestureDetector(onLongPressStart: _openMenu, child: header),
        items: [
          PopupItem(icon: AppIcons.edit, label: 'Edit', onTap: widget.onEdit!),
          PopupItem(
            icon: AppIcons.share,
            label: 'Share',
            onTap: widget.onShare!,
          ),
          PopupItem(
            icon: AppIcons.delete,
            label: 'Delete',
            color: colors.expense,
            onTap: widget.onDelete!,
          ),
        ],
      ),
    );
  }

  Widget _header(
    AppColors colors,
    Project p, {
    required IconData icon,
    required Color tint,
    required Color iconColor,
  }) {
    final txns = widget.txns;
    final spent = txns.fold(
      0.0,
      (sum, t) => t.isExpense ? sum + t.amount : sum,
    );
    final earned = txns.fold(
      0.0,
      (sum, t) => t.type == 'income' ? sum + t.amount : sum,
    );
    // The card's money column shows what the event cost; an income-only
    // event shows what it brought in instead of a bare zero.
    final showIncome = spent == 0 && earned > 0;
    final count = txns.length;
    final countLabel = count == 1 ? '1 entry' : '$count entries';
    final subtitle = txns.isEmpty
        ? countLabel
        : '${appDayRange(txns.first.dateTime, txns.last.dateTime)} · '
              '$countLabel';

    return SizedBox(
      height: _ThreadGrid.headerHeight,
      child: InkWell(
        onTap: widget.onToggle,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _ThreadGrid.entryPadX,
          ),
          child: Row(
            children: [
              AppIconTile(
                style: AppIconTiles.medium,
                tint: tint,
                alwaysFilled: true,
                child: AppIcon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: _ThreadGrid.gap),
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
                        fontSize: _ThreadGrid.headerTitleSize,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                        shadows: const <Shadow>[],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      key: ValueKey('event-subtitle-${p.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        fontSize: _ThreadGrid.headerSubtitleSize,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _ThreadGrid.gap),
              AmountText(
                showIncome ? earned : spent,
                key: ValueKey('event-total-${p.id}'),
                type: showIncome ? 'income' : 'expense',
                textAlign: TextAlign.right,
                hidden: widget.store.hideBalance,
                style: AppType.amount.copyWith(
                  fontSize: _ThreadGrid.headerTotalSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// An entry that rebuilds alone when its own selection changes. [above]
  /// is the entry over it: two selected rows get a thin line between them.
  Widget _selectable(AppColors colors, Txn t, Txn? above) {
    final selection = widget.selection;
    if (selection == null) return _entry(colors, t, 0);
    return SelectionBuilder<(bool, bool, bool)>(
      key: ValueKey('event-entry-${t.id}'),
      listenable: selection,
      select: () => (
        selection.active,
        selection.contains(t.id),
        above != null && selection.contains(above.id),
      ),
      builder: (context, state) {
        final (selecting, selected, joined) = state;
        void toggle() => selection.toggle(t.id);
        return MergeSemantics(
          child: Semantics(
            selected: selecting ? selected : null,
            onLongPressHint: selected ? 'Unselect' : 'Select',
            child: GestureDetector(
              onLongPress: () {
                Haptics.tap();
                toggle();
              },
              child: SelectionFill(
                selected: selected,
                builder: (context, fill) => Stack(
                  children: [
                    _entry(colors, t, fill),
                    if (selected && joined)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 1,
                        child: ColoredBox(
                          color: Color.alphaBlend(colors.hairline, colors.card),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// [fill] is how far the selected fill is in; the ink follows it.
  Widget _entry(AppColors colors, Txn t, double fill) {
    Color ink(Color rest) => Color.lerp(rest, colors.onAccent, fill)!;
    final category = widget.store.categoryOf(t.categoryId);
    final title = t.note.isEmpty ? category.name : t.note;
    final subtitle =
        '${appDayShort(t.dateTime)} · ${category.name} · ${_modeLabel(t.mode)}';
    return InkWell(
      onTap: () {
        final selection = widget.selection;
        if (selection != null && selection.active) {
          Haptics.selection();
          selection.toggle(t.id);
          return;
        }
        showEntryActions(context, widget.store, t);
      },
      // No pressed box on an entry row.
      highlightColor: Colors.transparent,
      child: SizedBox(
        height: _ThreadGrid.entryHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _ThreadGrid.entryPadX,
          ),
          child: Row(
            children: [
              SizedBox(
                width: _ThreadGrid.tile,
                child: Center(
                  child: CategoryTile(
                    category: category,
                    size: AppIconTileSize.small,
                    backing: fill,
                  ),
                ),
              ),
              const SizedBox(width: _ThreadGrid.gap),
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
                        fontSize: _ThreadGrid.entryTitleSize,
                        fontWeight: FontWeight.w500,
                        color: ink(colors.textPrimary),
                        shadows: const <Shadow>[],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        fontSize: _ThreadGrid.entrySubtitleSize,
                        color: ink(colors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _ThreadGrid.gap),
              AmountText(
                t.amount,
                key: ValueKey('event-entry-amount-${t.id}'),
                type: t.type,
                colored: false,
                textAlign: TextAlign.right,
                hidden: widget.store.hideBalance,
                style: AppType.amount.copyWith(
                  fontSize: _ThreadGrid.entryTitleSize,
                  fontWeight: FontWeight.w600,
                  color: ink(t.type == 'income' ? colors.income : colors.expense),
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
