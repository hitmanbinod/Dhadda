import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'form/form.dart';
import 'remove_badge.dart';
import 'saved_check.dart';

/// The heading of a form section, as in "Category".
class FormSectionTitle extends StatelessWidget {
  const FormSectionTitle(
    this.title, {
    super.key,
    this.maxLines = 1,
    this.trailing,
  });

  final String title;

  /// A quiet count at the row's end.
  final String? trailing;

  /// A sheet's own section names may wrap at large text.
  final int maxLines;

  /// Cap height of the UI font as a share of its size (Roboto, 0.711).
  static const double capHeightRatio = 0.71;

  static TextStyle styleOf(BuildContext context) =>
      DefaultTextStyle.of(context).style.merge(
        AppType.title.copyWith(
          fontSize: DesignTokens.formTitleSize,
          color: AppColors.of(context).textPrimary,
        ),
      );

  /// How far the top of the capital letters sits below the top of a row of
  /// [rowHeight] that centres the title (the `ChoiceGrid` header is 48dp
  /// tall because of its "New" button). It lets a screen make the visible
  /// gap above a title exact: gap = spacer + this. It reads the font's real
  /// baseline, so it holds for any font and text scale.
  static double inkInset(BuildContext context, {required double rowHeight}) {
    final painter = TextPainter(
      text: TextSpan(text: 'Category', style: styleOf(context)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final line = painter.height;
    final baseline = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter.dispose();
    final row = line > rowHeight ? line : rowHeight;
    final cap = MediaQuery.textScalerOf(context)
        .scale(DesignTokens.formTitleSize * capHeightRatio);
    return (row - line) / 2 + baseline - cap;
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(
      title,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: AppType.title.copyWith(
        fontSize: DesignTokens.formTitleSize,
        color: AppColors.of(context).textPrimary,
      ),
    );
    return Semantics(
      header: true,
      child: trailing == null
          ? text
          : Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: Spacing.sm),
                Text(
                  trailing!,
                  style: AppType.caption.copyWith(
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ],
            ),
    );
  }
}

/// One tile of a [ChoiceGrid].
class ChoiceGridItem {
  const ChoiceGridItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.glyph,
    this.color,
    this.removable = true,
  });

  final String id;
  final String label;

  /// What the tile reports as its icon; [glyph] is what it draws.
  final IconData icon;

  /// Draws the icon or emoji at [size] in [ink].
  final Widget Function(double size, Color ink) glyph;

  /// The item's own colour, or null for a neutral tile.
  final Color? color;

  final bool removable;
}

/// Icon above label, in a [ChoiceTile]. The icon and
/// its tint always keep the item's own colour, selected or not, since that
/// colour is how items are told apart. Selection shows only in the label and
/// the tile border.
class ChoiceFace extends StatelessWidget {
  const ChoiceFace({
    super.key,
    required this.item,
    required this.selected,
    this.checked = false,
  });

  final ChoiceGridItem item;
  final bool selected;

  /// The glyph shows the saved check.
  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final saved = item.color;
    final ink = saved == null
        ? colors.textSecondary
        : glyphColorOnTile(
            saved,
            AppIconTile.fillOf(
              context,
              style: AppIconTiles.small,
              tint: saved,
              alwaysFilled: true,
            ),
            Theme.of(context).brightness,
          );
    // Long-press must never turn the label into selectable text (the yellow
    // underline/handle), on the tile or on the dragged copy.
    return SelectionContainer.disabled(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIconTile(
            style: AppIconTiles.small,
            tint: ink,
            alwaysFilled: true,
            child: SavedCheckSwap(
              checked: checked,
              size: DesignTokens.formPaymentIconSize,
              ink: ink,
              child: item.glyph(DesignTokens.formPaymentIconSize, ink),
            ),
          ),
          const SizedBox(height: 2),
          // The name's own room, always two lines high, so the glyphs of a row
          // stand level whether a name takes one line or two.
          Expanded(
            child: Center(
              child: _ChoiceName(
                item.label,
                style: AppType.caption.copyWith(
                  fontSize: DesignTokens.formChoiceLabelSize,
                  height: _ChoiceName.lineHeight,
                  fontWeight: FontWeight.w600,
                  color: selected ? colors.accent : colors.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tile's name: one line, or two broken between words ("Food &" / "Drinks").
/// A long single word shrinks to fit instead of breaking.
class _ChoiceName extends StatelessWidget {
  const _ChoiceName(this.text, {required this.style});

  final String text;
  final TextStyle style;

  static const double lineHeight = 1.1;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      double widthOf(String s) {
        final painter = TextPainter(
          text: TextSpan(
            text: s,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      }

      final words = text.trim().split(RegExp(r'\s+'));
      double? width;
      if (words.length > 1 && widthOf(text) > box.maxWidth) {
        // The break that makes the two lines most alike: a box this wide
        // wraps the name there.
        for (var i = 1; i < words.length; i++) {
          final top = words.take(i).join(' ');
          final bottom = words.skip(i).join(' ');
          final wide = math.max(widthOf(top), widthOf(bottom));
          if (width == null || wide < width) width = wide;
        }
      }
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: width?.ceilToDouble(),
          child: Text(
            text,
            maxLines: width == null ? 1 : 2,
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
      );
    },
  );
}

/// The one picker for things the owner can add to: a "New" button, five
/// columns by two rows per page, and a long press to edit and reorder. Used
/// for categories and for group types. Tile keys are `<keyPrefix>-<id>`.
class ChoiceGrid extends StatefulWidget {
  const ChoiceGrid({
    super.key,
    required this.title,
    required this.keyPrefix,
    required this.items,
    required this.selectedId,
    required this.onSelect,
    required this.onNew,
    required this.onEdit,
    required this.onDelete,
    required this.onReorder,
    this.openOnSelected = false,
    this.checkedId,
  });

  final String title;
  final String keyPrefix;
  final List<ChoiceGridItem> items;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final VoidCallback onNew;
  final ValueChanged<String> onEdit;
  final ValueChanged<String> onDelete;
  final Future<void> Function(String id, int index) onReorder;

  /// Start on the page holding the selection, for forms that edit something.
  final bool openOnSelected;

  /// The tile whose glyph shows a check mark (the saved moment), if any.
  final String? checkedId;

  static const int rows = 2;

  /// Below this a five-across tile has no room left for its name.
  static const double _minTileWidth = 56;

  /// Five across, or four on a very narrow screen and with large text, where
  /// the names would shrink too far. [width] is the grid's own width.
  static int columnsFor(BuildContext context, double width) {
    final fits = (width - Spacing.sm * 4) / 5 >= _minTileWidth;
    return fits && MediaQuery.textScalerOf(context).scale(1) <= 1.3 ? 5 : 4;
  }

  /// Around the glyph and the name, inside the tile's border.
  static const EdgeInsets tilePadding = EdgeInsets.symmetric(
    horizontal: 2,
    vertical: Spacing.xs,
  );

  @override
  State<ChoiceGrid> createState() => ChoiceGridState();
}

class ChoiceGridState extends State<ChoiceGrid> with TickerProviderStateMixin {
  bool _reordering = false;
  int _page = 0;
  int _columns = 5;
  int get _perPage => _columns * ChoiceGrid.rows;
  PageController? _pagerOrNull;
  PageController get _pager => _pagerOrNull!;

  // One drag layer above the pager. The flat order and the finger position in
  // root coordinates are the only drag state; per-frame position lives in the
  // notifier and is read only by the overlay's offset/transform.
  List<String>? _dragOrder;
  String? _dragId;
  int _dragSlot = 0;
  double _tileWidth = 0;
  final GlobalKey _gridKey = GlobalKey();
  OverlayEntry? _dragOverlay;
  ValueNotifier<Offset>? _dragPosition;
  AnimationController? _dropController;
  bool _dropping = false;

  // Edge paging: the outer two thirds of the side columns, 400ms hold, one page per hold, 600ms re-arm.
  int _dragEdge = 0; // -1 left, 1 right, 0 none
  Timer? _edgeTimer;
  Timer? _edgeRearmTimer;
  bool _edgeCanPage = true;
  int _extraPages = 0;
  PointerRoute? _dragUpRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Every form gives the grid the screen less its two edges.
    final columns = ChoiceGrid.columnsFor(
      context,
      MediaQuery.sizeOf(context).width - Spacing.screen * 2,
    );
    if (_pagerOrNull == null) {
      _columns = columns;
      if (widget.openOnSelected) {
        final i = widget.items.indexWhere((e) => e.id == widget.selectedId);
        if (i > 0) _page = i ~/ _perPage;
      }
      _pagerOrNull = PageController(initialPage: _page);
    } else if (columns != _columns && _dragId == null) {
      // The phone was turned, or its text size changed: keep the first tile
      // of the page in view.
      final first = _page * _perPage;
      _columns = columns;
      _page = first ~/ _perPage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncPager();
      });
    }
  }

  @override
  void didUpdateWidget(ChoiceGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragId == null && oldWidget.items.length != widget.items.length) {
      _extraPages = 0;
    }
  }

  @override
  void dispose() {
    _pagerOrNull?.dispose();
    _edgeTimer?.cancel();
    _edgeRearmTimer?.cancel();
    _dropController?.dispose();
    if (_dragUpRoute != null) {
      WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_dragUpRoute!);
      _dragUpRoute = null;
    }
    _dragOverlay?.remove();
    _dragPosition?.dispose();
    super.dispose();
  }

  int _pagesFor(int total) => (total / _perPage).ceil().clamp(1, 9999);

  /// Ends edit mode and discards any temporary trailing page. Returns whether
  /// there was anything to end, so a back button can stop there.
  bool exitEditing() {
    if (!_reordering && _extraPages == 0) return false;
    if (_dropping) return true; // let the drop commit finish first
    _edgeTimer?.cancel();
    _edgeRearmTimer?.cancel();
    if (_dragUpRoute != null) {
      WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_dragUpRoute!);
      _dragUpRoute = null;
    }
    _dragOverlay?.remove();
    _dragOverlay = null;
    _dragPosition?.dispose();
    _dragPosition = null;
    final pages = _pagesFor(widget.items.length);
    setState(() {
      _reordering = false;
      _dragOrder = null;
      _dragId = null;
      _dragEdge = 0;
      _extraPages = 0;
      if (_page >= pages) _page = pages - 1;
    });
    _syncPager();
    return true;
  }

  void _syncPager() {
    if (_pager.hasClients && (_pager.page ?? 0).round() != _page) {
      _pager.jumpToPage(_page);
    }
  }

  ChoiceGridItem? _item(String id) {
    for (final e in widget.items) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// One 72dp / 16dp-radius tile, identical in normal and edit mode. Edit
  /// mode only adds the red remove badge; a long press starts the drag in the
  /// same gesture (see [_startDrag]).
  Widget _tile(ChoiceGridItem item) {
    final selected = widget.selectedId == item.id;
    final dragging = _dragId == item.id;
    final tile = ChoiceTile(
      key: ValueKey('${widget.keyPrefix}-${item.id}'),
      label: item.label,
      icon: item.icon,
      selected: selected,
      radius: DesignTokens.formPaymentTileRadius,
      padding: ChoiceGrid.tilePadding,
      onTap: _reordering
          ? () => widget.onEdit(item.id)
          : () => widget.onSelect(item.id),
      content: ChoiceFace(
        item: item,
        selected: selected,
        checked: widget.checkedId == item.id,
      ),
    );
    final body = SizedBox(
      height: DesignTokens.formChoiceTileHeight,
      child: Opacity(opacity: dragging ? 0.35 : 1, child: tile),
    );
    if (!_reordering || !item.removable) return body;
    return Stack(
      // Fill the slot in both modes; loose fit shrinks the tile to its
      // intrinsic width as soon as the badge enters the Stack.
      fit: StackFit.expand,
      children: [
        body,
        RemoveBadge.positioned(
          key: Key('${widget.keyPrefix}-remove-${item.id}'),
          label: 'Delete ${item.label}',
          onTap: () => widget.onDelete(item.id),
        ),
      ],
    );
  }

  /// Keeps the scaled dragged tile inside the screen.
  Offset _clampToScreen(Offset p) {
    final size = MediaQuery.sizeOf(context);
    final halfW = _tileWidth * 0.53;
    final halfH = DesignTokens.formChoiceTileHeight * 0.53;
    return Offset(
      p.dx.clamp(halfW, size.width - halfW),
      p.dy.clamp(halfH, size.height - halfH),
    );
  }

  /// The grid viewport as laid out right now. Cell positions are always
  /// worked out from it at the moment of use, so scrolling the form (or the
  /// keyboard moving it) can never leave the drag aiming at old positions.
  RenderBox? get _gridBox {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    return box != null && box.hasSize ? box : null;
  }

  /// Centre of cell [j] of the shown page, in grid coordinates.
  Offset _cellCenter(int j) {
    const gap = Spacing.sm;
    const h = DesignTokens.formChoiceTileHeight;
    return Offset(
      (j % _columns) * (_tileWidth + gap) + _tileWidth / 2,
      (j ~/ _columns) * (h + gap) + h / 2,
    );
  }

  /// Nearest cell of the page currently shown, never the original page.
  int _slotAt(Offset global) {
    final box = _gridBox;
    if (box == null || _tileWidth <= 0) return -1;
    final total = _dragOrder?.length ?? widget.items.length;
    final count = (total - _page * _perPage).clamp(0, _perPage);
    if (count <= 0) return -1;
    final local = box.globalToLocal(global);
    var best = 0;
    var bestDistance = double.infinity;
    for (var j = 0; j < count; j++) {
      final d = (_cellCenter(j) - local).distanceSquared;
      if (d < bestDistance) {
        bestDistance = d;
        best = j;
      }
    }
    return (_page * _perPage + best).clamp(0, total - 1);
  }

  Offset? _slotCenter(int slot) {
    final box = _gridBox;
    if (box == null) return null;
    final j = slot - _page * _perPage;
    if (j < 0 || j >= _perPage) return null;
    return box.localToGlobal(_cellCenter(j));
  }

  void _startDrag(Offset position) {
    if (_dragId != null || _dropping) return;
    // Start from what is on screen: a previous drop may still be saving.
    final ids = {for (final e in widget.items) e.id};
    final pending = _dragOrder;
    final order =
        pending != null &&
            pending.length == ids.length &&
            pending.every(ids.contains)
        ? List<String>.from(pending)
        : [for (final e in widget.items) e.id];
    final slot = _slotAt(position);
    if (slot < 0 || slot >= order.length) return;
    Haptics.selection();
    _edgeTimer?.cancel();
    _edgeRearmTimer?.cancel();
    _dragPosition?.dispose();
    _dragPosition = ValueNotifier<Offset>(_clampToScreen(position));
    setState(() {
      _reordering = true;
      _dragId = order[slot];
      _dragSlot = slot;
      _dragOrder = List<String>.from(order);
      _dragEdge = 0;
      _edgeCanPage = true;
      _extraPages = 0;
    });
    // The tile can move pages mid-drag; a global pointer route catches the
    // drop regardless of which widget is under the finger.
    if (_dragUpRoute != null) {
      WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_dragUpRoute!);
    }
    _dragUpRoute = (event) {
      if (event is PointerUpEvent) _endDrag();
    };
    WidgetsBinding.instance.pointerRouter.addGlobalRoute(_dragUpRoute!);
    _dragOverlay?.remove();
    final id = _dragId!;
    _dragOverlay = OverlayEntry(
      builder: (context) {
        final colors = AppColors.of(context);
        final item = _item(id);
        if (item == null) return const SizedBox.shrink();
        return ValueListenableBuilder<Offset>(
          valueListenable: _dragPosition!,
          builder: (context, at, _) {
            final screen = MediaQuery.sizeOf(context);
            final w = _tileWidth;
            const h = DesignTokens.formChoiceTileHeight;
            final left = at.dx.clamp(w * 0.53, screen.width - w * 0.53);
            final top = at.dy.clamp(h * 0.53, screen.height - h * 0.53);
            return Positioned(
              left: left - w / 2,
              top: top - h / 2,
              child: IgnorePointer(
                child: Transform.scale(
                  scale: 1.06,
                  child: Container(
                    width: w,
                    height: h,
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: AppShape.of(context)
                          .cornerRadius(DesignTokens.formPaymentTileRadius),
                      border: Border.all(
                        width: DesignTokens.formChoiceBorder,
                        color: colors.cardBorder,
                      ),
                      boxShadow: [
                        BoxShadow(color: colors.shadow, blurRadius: 8),
                      ],
                    ),
                    child: ChoiceFace(
                      item: item,
                      selected: widget.selectedId == id,
                      checked: widget.checkedId == id,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    Overlay.of(context, rootOverlay: true).insert(_dragOverlay!);
  }

  void _moveDrag(Offset global) {
    _dragPosition?.value = _clampToScreen(global);
    final order = _dragOrder;
    if (order == null || _dragId == null) return;
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(global);
    final zone = _tileWidth * 2 / 3;
    var edge = 0;
    if (local.dx <= zone) edge = -1;
    if (local.dx >= box.size.width - zone) edge = 1;
    if (edge != _dragEdge) {
      _edgeTimer?.cancel();
      _edgeRearmTimer?.cancel();
      _dragEdge = edge;
      _edgeCanPage = true;
      if (edge != 0) {
        _edgeTimer = Timer(
          const Duration(milliseconds: 400),
          () => _autoPage(edge),
        );
      }
    }
    final slot = _slotAt(global);
    if (slot < 0 || slot == _dragSlot) return;
    setState(() {
      final moving = order.removeAt(_dragSlot);
      order.insert(slot, moving);
      _dragSlot = slot;
    });
    Haptics.selection();
  }

  /// One animated page scroll per 400ms hold, re-armed every 600ms while the
  /// finger stays at the edge. The tile moves in the flat list at the same
  /// time, so hit-testing always uses the page currently shown.
  void _autoPage(int edge) {
    final order = _dragOrder;
    if (order == null || _dragId == null || !_edgeCanPage) return;
    if (!_pager.hasClients) return;
    final total = order.length;
    final pages = _pagesFor(widget.items.length) + _extraPages;
    final next = _page + (edge > 0 ? 1 : -1);
    if (next < 0) return;
    final duration = Motion.of(context, Motion.base);
    var target = 0;
    if (edge > 0 && next >= pages) {
      if (total - _page * _perPage != _perPage) return;
      setState(() => _extraPages = 1);
      target = total - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pager.hasClients) {
          _pager.animateToPage(next, duration: duration, curve: Motion.ease);
        }
      });
    } else {
      if (next >= pages) return;
      target = (edge > 0 ? next * _perPage : (next + 1) * _perPage - 1).clamp(
        0,
        total - 1,
      );
      _pager.animateToPage(next, duration: duration, curve: Motion.ease);
    }
    setState(() {
      final moving = order.removeAt(_dragSlot);
      order.insert(target, moving);
      _dragSlot = target;
      _page = next;
    });
    Haptics.selection();
    _edgeCanPage = false;
    _edgeRearmTimer?.cancel();
    _edgeRearmTimer = Timer(const Duration(milliseconds: 600), () {
      _edgeCanPage = true;
      if (_dragEdge == edge && _dragId != null) _autoPage(edge);
    });
  }

  /// Animates the copy into its slot, then writes the order exactly once.
  void _endDrag() {
    if (_dragId == null || _dropping) return;
    if (_dragUpRoute != null) {
      WidgetsBinding.instance.pointerRouter.removeGlobalRoute(_dragUpRoute!);
      _dragUpRoute = null;
    }
    _edgeTimer?.cancel();
    _edgeRearmTimer?.cancel();
    final order = _dragOrder;
    final id = _dragId;
    final slot = _dragSlot;
    final from = _dragPosition?.value ?? Offset.zero;
    final target = _slotCenter(slot) ?? from;
    _dropping = true;
    _dropController?.dispose();
    _dropController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    final anim = Tween<Offset>(begin: from, end: target).animate(
      CurvedAnimation(parent: _dropController!, curve: Curves.easeOutBack),
    );
    anim.addListener(() {
      if (_dragPosition != null) {
        _dragPosition!.value = _clampToScreen(anim.value);
      }
    });
    _dropController!.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _dropController?.dispose();
        _dropController = null;
        _commitDrop(order, id, slot);
      }
    });
    _dropController!.forward();
  }

  Future<void> _commitDrop(List<String>? order, String? id, int slot) async {
    _dragOverlay?.remove();
    _dragOverlay = null;
    _dragPosition?.dispose();
    _dragPosition = null;
    _dropping = false;
    _dragEdge = 0;
    final pages = _pagesFor(order?.length ?? 0);
    // The dropped order stays on screen until the save has landed, so the
    // tiles never flick back to the old order for a frame in between.
    setState(() {
      _dragId = null;
      _dragEdge = 0;
      _extraPages = 0;
      if (_page >= pages) _page = pages - 1;
    });
    _syncPager();
    if (order != null && id != null) {
      try {
        await widget.onReorder(id, slot);
      } finally {
        if (mounted && _dragId == null) setState(() => _dragOrder = null);
      }
    } else if (mounted) {
      setState(() => _dragOrder = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final byId = {for (final e in widget.items) e.id: e};
    final order = _dragOrder ?? [for (final e in widget.items) e.id];
    final items = [
      for (final id in order)
        if (byId[id] != null) byId[id]!,
    ];
    final pages = _pagesFor(items.length) + _extraPages;
    if (_page >= pages) _page = pages - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: FormSectionTitle(widget.title)),
            TextButton.icon(
              key: Key('add-new-${widget.keyPrefix}'),
              onPressed: () => _reordering ? exitEditing() : widget.onNew(),
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                minimumSize: const Size(
                  DesignTokens.formBackTap,
                  DesignTokens.formBackTap,
                ),
                padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: AppType.body
                    .inFont(context)
                    .copyWith(
                      fontSize: DesignTokens.formNewButtonSize,
                      fontWeight: FontWeight.w500,
                    ),
              ),
              icon: Icon(
                _reordering ? AppIcons.check : AppIcons.add,
                size: DesignTokens.formNewIconSize,
              ),
              label: Text(_reordering ? 'Done' : 'New'),
            ),
          ],
        ),
        const SizedBox(height: Spacing.xs),
        if (_reordering)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.sm),
            child: Text(
              'Tap to edit · Drag to reorder',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        // One long-press-then-drag layer above the pager. A plain horizontal
        // swipe leaves this recogniser alone and still reaches the pager.
        GestureDetector(
          // Touch-only gesture: a nameless long-press node would only confuse
          // a screen reader; the tiles inside keep their own names.
          excludeFromSemantics: true,
          onLongPressStart: (d) => _startDrag(d.globalPosition),
          onLongPressMoveUpdate: (d) => _moveDrag(d.globalPosition),
          onLongPressEnd: (_) => _endDrag(),
          child: SizedBox(
            key: _gridKey,
            height:
                DesignTokens.formChoiceTileHeight * ChoiceGrid.rows +
                Spacing.sm,
            // The pager reaches past the page's 20dp margins, to the screen's
            // edges: two pages keep both margins between them, and a page is
            // only dropped once it is off the screen.
            child: LayoutBuilder(
              builder: (context, box) => OverflowBox(
                maxWidth: box.maxWidth + Spacing.screen * 2,
                child: PageView.builder(
                  controller: _pager,
                  physics: _dragId != null
                      ? const NeverScrollableScrollPhysics()
                      : const AlwaysScrollableScrollPhysics(),
                  clipBehavior: Clip.none,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemCount: pages,
                  itemBuilder: (context, page) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.screen,
                    ),
                    child: _gridPage(items, page, colors),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (pages > 1)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pages; i++)
                  AnimatedContainer(
                    key: Key('${widget.keyPrefix}-dot-$i'),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    width: i == _page ? 18 : 6,
                    height: i == _page ? 8 : 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page
                          ? colors.accent
                          : colors.textSecondary.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _gridPage(List<ChoiceGridItem> items, int page, AppColors colors) {
    final count = (items.length - page * _perPage).clamp(0, _perPage);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = Spacing.sm;
        const height = DesignTokens.formChoiceTileHeight;
        final width = (box.maxWidth - gap * (_columns - 1)) / _columns;
        _tileWidth = width;
        return Stack(
          children: [
            for (var j = 0; j < count; j++)
              AnimatedPositioned(
                key: ValueKey('slot-${items[page * _perPage + j].id}'),
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutBack,
                left: (j % _columns) * (width + gap),
                top: (j ~/ _columns) * (height + gap),
                width: width,
                height: height,
                child: _tile(items[page * _perPage + j]),
              ),
          ],
        );
      },
    );
  }
}
