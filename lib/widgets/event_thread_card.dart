import 'dart:math' as math;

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
  static const double gap = 12;

  /// The event's own row and each entry's.
  static const double row = 60;
  static const double tileGap = 2;

  /// Above the event and under its last row, when the card is its own.
  static const double pad = Spacing.cardRows;

  /// Left and right of a row.
  static const double inset = Spacing.cardInset;

  /// Right of the header's text when the dots stand there, and of their 48dp
  /// target.
  static const double dotsRoom = 43;
  static const double dotsInset = -1;
}

/// The colour default stored for an event that has never been given one.
/// Together with a zero icon it marks "no saved values", so the tile falls
/// back to the calendar glyph and the active accent.
const int kUnsetProjectColor = 0xFF009688;

/// Vertical connector segments, measured in card-local dp. Each segment is
/// drawn strictly in a gap: two dp below one tile and two dp above the next.
@visibleForTesting
class EventThreadLine {
  const EventThreadLine(this.count, {this.row = _ThreadGrid.row});

  final int count;

  /// One row's height; the event's own row is the first.
  final double row;

  /// Tile top/bottom of entry [i]; -1 is the event itself.
  double tileTop(int i) =>
      (i + 1) * row + (row - _ThreadGrid.tile) / 2;

  double tileBottom(int i) => tileTop(i) + _ThreadGrid.tile;

  /// The line is absent when collapsed (count == 0) and stops at the last
  /// entry tile — there is never a segment below it.
  List<({double top, double bottom})> get segments {
    return [
      for (var i = 0; i < count; i++)
        (
          top: tileBottom(i - 1) + _ThreadGrid.tileGap,
          bottom: tileTop(i) - _ThreadGrid.tileGap,
        ),
    ];
  }
}

/// Solid, rounded 2dp thread strokes. Kept public so geometry can be checked
/// without rasterising the card.
@visibleForTesting
class EventThreadLinePainter extends CustomPainter {
  const EventThreadLinePainter({
    required this.segments,
    required this.color,
    required this.x,
  });

  final List<({double top, double bottom})> segments;
  final Color color;

  /// Centre of the shared tile column, in card-local dp.
  final double x;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final s in segments) {
      canvas.drawLine(
        Offset(x, s.top),
        Offset(x, s.bottom),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant EventThreadLinePainter old) =>
      old.color != color ||
      old.x != x ||
      old.segments.length != segments.length ||
      (segments.isNotEmpty && old.segments.first != segments.first);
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
    this.showDots = false,
    this.onEdit,
    this.onShare,
    this.onDelete,
    this.selection,
    this.bare = false,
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

  /// A three-dot button at the end of the header opens the same menu
  /// (Ledger, where managing events is the point). Off, a long press does.
  final bool showDots;
  final VoidCallback? onEdit;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;

  /// Makes entries selectable (History): holding one selects it, and only the
  /// header, not the whole card, opens the menu on a long press.
  final HistorySelection? selection;

  /// One of several events in a card they share (Home): no card of its own,
  /// and what counts or dates a row stands under its amount.
  final bool bare;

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
      tint.withValues(alpha: 0.45),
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
      child: widget.bare
          ? KeyedSubtree(
              key: ValueKey('event-card-${p.id}'),
              child: _thread(colors, p, tint, iconColor, lineColor),
            )
          : AppCard(
              key: ValueKey('event-card-${p.id}'),
              padding: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.only(
                  top: _ThreadGrid.pad,
                  // Entries bring it, so that a selected one is filled to the
                  // card's edge.
                  bottom: _shown ? 0 : _ThreadGrid.pad,
                ),
                child: _thread(colors, p, tint, iconColor, lineColor),
              ),
            ),
    );
  }

  bool get _shown => widget.expanded && widget.txns.isNotEmpty;

  Widget _thread(
    AppColors colors,
    Project p,
    Color tint,
    Color iconColor,
    Color lineColor,
  ) => Stack(
    children: [
      if (_shown)
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: EventThreadLinePainter(
                segments: EventThreadLine(
                  widget.txns.length,
                  row: _rowHeight,
                ).segments,
                color: lineColor,
                x: _ThreadGrid.inset + _ThreadGrid.tile / 2,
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
          // Nothing to animate under reduced motion: a zero-length size
          // animation would end inside its own layout.
          if (Motion.of(context) == Duration.zero)
            _entries(colors)
          else
            AnimatedSize(
              duration: Motion.base,
              curve: Motion.ease,
              alignment: Alignment.topCenter,
              child: _entries(colors),
            ),
        ],
      ),
    ],
  );

  Widget _entries(AppColors colors) => widget.expanded
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.txns.length; i++)
              _selectable(
                colors,
                widget.txns[i],
                i == 0 ? null : widget.txns[i - 1],
                last: !widget.bare && i == widget.txns.length - 1,
              ),
          ],
        )
      : const SizedBox(width: double.infinity);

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
        buttonBuilder: (context, open, toggle) => widget.showDots
            ? Stack(
                children: [
                  header,
                  Positioned(
                    top: 0,
                    bottom: 0,
                    // The dots' centre is 24dp from the card's edge.
                    right: _ThreadGrid.dotsInset,
                    child: IconButton(
                      key: ValueKey('event-dots-${p.id}'),
                      tooltip: 'Event options',
                      onPressed: toggle,
                      constraints: const BoxConstraints.tightFor(
                        width: Sizes.minTap,
                        height: Sizes.minTap,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        AppIcons.moreVertical,
                        size: 24,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              )
            : widget.selection == null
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
    final range = txns.isEmpty
        ? ''
        : appDayRange(txns.first.dateTime, txns.last.dateTime);
    final subtitle = widget.bare && range.isNotEmpty
        ? range
        : range.isEmpty
        ? countLabel
        : '$range · $countLabel';

    return SizedBox(
      height: _rowHeight,
      child: InkWell(
        onTap: widget.onToggle,
        child: Padding(
          padding: EdgeInsets.only(
            left: _ThreadGrid.inset,
            right: widget.showDots ? _ThreadGrid.dotsRoom : _ThreadGrid.inset,
          ),
          child: Row(
            children: [
              AppIconTile(
                style: AppIconTiles.medium,
                tint: tint,
                alwaysFilled: true,
                child: AppIcon(icon, color: iconColor, size: AppIconSize.nav),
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
                      style: AppType.value.copyWith(color: colors.textPrimary),
                    ),
                    Text(
                      subtitle,
                      key: ValueKey('event-subtitle-${p.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.label.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _ThreadGrid.gap),
              _aside(
                AmountText(
                  showIncome ? earned : spent,
                  key: ValueKey('event-total-${p.id}'),
                  type: showIncome ? 'income' : 'expense',
                  // A total under a name is not one entry: no minus on Home.
                  signed: !widget.bare || showIncome,
                  colored: showIncome,
                  textAlign: TextAlign.right,
                  hidden: widget.store.hideBalance,
                  style: AppType.value.copyWith(
                    fontFeatures: AppType.tabular,
                    color: showIncome ? null : colors.textPrimary,
                  ),
                ),
                countLabel,
                colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A row's height, taller only when large text needs it.
  double get _rowHeight {
    final lines = MediaQuery.textScalerOf(context);
    final text = lines.scale(16) * 22 / 16 + lines.scale(14) * 20 / 14;
    return math.max(_ThreadGrid.row, text + 8);
  }

  /// The amount, and on Home what belongs under it.
  Widget _aside(Widget amount, String under, Color quiet) => widget.bare
      ? Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            amount,
            Text(
              under,
              maxLines: 1,
              style: AppType.label.copyWith(color: quiet),
            ),
          ],
        )
      // Large text on a small phone: the amount shrinks before the name goes.
      : ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width / 2,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: amount,
          ),
        );

  /// An entry that rebuilds alone when its own selection changes. [above]
  /// is the entry over it: two selected rows get a thin line between them.
  Widget _selectable(
    AppColors colors,
    Txn t,
    Txn? above, {
    required bool last,
  }) {
    final selection = widget.selection;
    if (selection == null) return _entry(colors, t, 0, last);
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
                    _entry(colors, t, fill, last),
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
  Widget _entry(AppColors colors, Txn t, double fill, bool last) {
    Color ink(Color rest) => Color.lerp(rest, colors.onAccent, fill)!;
    final category = widget.store.categoryOf(t.categoryId);
    final title = t.note.isEmpty ? category.name : t.note;
    final kind = '${category.name} · ${paymentModeLabel(t.mode)}';
    final day = appDayShort(t.dateTime);
    final subtitle = widget.bare ? kind : '$day · $kind';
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
        height: _rowHeight + (last ? _ThreadGrid.pad : 0),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            _ThreadGrid.inset,
            0,
            _ThreadGrid.inset,
            last ? _ThreadGrid.pad : 0,
          ),
          child: Row(
            children: [
              CategoryTile(category: category, backing: fill),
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
                      style: AppType.value.copyWith(
                        color: ink(colors.textPrimary),
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.label.copyWith(
                        color: ink(colors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _ThreadGrid.gap),
              _aside(
                AmountText(
                  t.amount,
                  key: ValueKey('event-entry-amount-${t.id}'),
                  type: t.type,
                  colored: false,
                  textAlign: TextAlign.right,
                  hidden: widget.store.hideBalance,
                  style: AppType.value.copyWith(
                    fontFeatures: AppType.tabular,
                    color: ink(
                      t.type == 'income'
                          ? colors.moneyIn
                          : colors.textPrimary,
                    ),
                  ),
                ),
                day,
                ink(colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
