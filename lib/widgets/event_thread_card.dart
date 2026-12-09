import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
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
  static const double menuTap = AppIconLiterals.eventMenuTap;
  static const double menuVisual = AppIconLiterals.eventMenuVisual;
  static const double menuIcon = 20;
  static const double headerTitleSize = 17;
  static const double entryTitleSize = 14;
  static const double headerSubtitleSize = 13;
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
      result.add(
        (
          top: tileBottom(i - 1) + _ThreadGrid.tileGap,
          bottom: tileTop(i) - _ThreadGrid.tileGap,
        ),
      );
    }
    return result;
  }
}

/// Solid, rounded 2dp thread strokes. Kept public so geometry can be checked
/// without rasterising the card.
@visibleForTesting
class EventThreadLinePainter extends CustomPainter {
  const EventThreadLinePainter({
    required this.segments,
    required this.color,
  });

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
/// [onToggle]. The three-dot menu (and long-press to open it) exists only when
/// [showMenu] is true.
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

    final hasIcon = p.icon != 0;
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

    final spent = widget.txns.fold(
      0.0,
      (sum, t) => t.isExpense ? sum + t.amount : sum,
    );

    return GestureDetector(
      // Long-press anywhere on the card opens the same menu as the button.
      onLongPress: widget.showMenu ? _menu.open : null,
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
                _header(
                  colors,
                  p,
                  spent,
                  icon: hasIcon
                      ? renderIcon(p.iconData)
                      : AppIcons.calendar,
                  tint: tint,
                  iconColor: iconColor,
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
                            for (final t in widget.txns) _entry(colors, t),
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

  Widget _header(
    AppColors colors,
    Project p,
    double spent, {
    required IconData icon,
    required Color tint,
    required Color iconColor,
  }) {
    return SizedBox(
      height: _ThreadGrid.headerHeight,
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: widget.onToggle,
              child: Padding(
                padding: const EdgeInsets.only(left: _ThreadGrid.entryPadX),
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
                            '${widget.txns.length} entries · '
                            'Spent ${money(spent)}',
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
                  ],
                ),
              ),
            ),
          ),
          if (widget.showMenu)
            AppPopupMenu(
              controller: _menu,
              buttonKey: ValueKey('event-menu-${p.id}'),
              tooltip: 'Event options',
              icon: AppIcons.moreVertical,
              iconSize: _ThreadGrid.menuIcon,
              tapSize: _ThreadGrid.menuTap,
              buttonBuilder: (context, open, toggle) => Semantics(
                container: true,
                label: 'Event options',
                button: true,
                child: SizedBox(
                  width: _ThreadGrid.menuTap,
                  height: _ThreadGrid.menuTap,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Keep the glyph's centre where the old 36dp button put
                      // it; only the hit area grows, the visual circle shrinks.
                      Positioned(
                        right: 2,
                        child: Container(
                          key: ValueKey('event-menu-visual-${p.id}'),
                          width: _ThreadGrid.menuVisual,
                          height: _ThreadGrid.menuVisual,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: open ? colors.selectedFill : null,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IconButton(
                          key: ValueKey('event-menu-${p.id}'),
                          tooltip: 'Event options',
                          onPressed: toggle,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: _ThreadGrid.menuTap,
                            height: _ThreadGrid.menuTap,
                          ),
                          style: IconButton.styleFrom(
                            minimumSize: const Size(
                              _ThreadGrid.menuTap,
                              _ThreadGrid.menuTap,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          iconSize: _ThreadGrid.menuIcon,
                          icon: Icon(
                            AppIcons.moreVertical,
                            size: _ThreadGrid.menuIcon,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              items: [
                PopupItem(
                  icon: AppIcons.edit,
                  label: 'Edit',
                  onTap: widget.onEdit!,
                ),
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
        ],
      ),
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
                        color: colors.textPrimary,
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
                        color: colors.textSecondary,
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
                textAlign: TextAlign.right,
                style: AppType.amount.copyWith(
                  fontSize: _ThreadGrid.entryTitleSize,
                  fontWeight: FontWeight.w600,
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
