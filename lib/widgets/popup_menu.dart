import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../theme/icon_tokens.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'form/form_sheet.dart' show FormSheetShell;
import 'form/sheet_style.dart';
import 'page.dart' show tabScrollBottomPadding;

/// One row of [AppPopupMenu] / [AppPopupPanel]. [color] overrides both the
/// icon and the label (used for destructive actions); [dividerBefore] inserts
/// the menu hairline above the row.
class PopupItem {
  /// Either [icon] or [iconWidget] must be supplied. The widget form is used
  /// by account rows so their own glyph/emoji is shown at the menu icon size.
  final IconData? icon;
  final Widget? iconWidget;
  final Key? itemKey;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final bool dividerBefore;
  final bool selected;

  /// Short text at the row's end, such as a count, in the accent.
  final String? value;

  /// What a screen reader says for [value] when the text alone is too terse.
  final String? valueLabel;

  const PopupItem({
    this.icon,
    this.iconWidget,
    this.itemKey,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.color,
    this.dividerBefore = false,
    this.selected = false,
    this.value,
    this.valueLabel,
  });
}

/// The surface of every popup and dropdown: the card's own fill, a hairline
/// around it, a soft shadow and 8dp around the rows. It hugs its widest row,
/// between [minWidth] and the screen less its two 20dp edges.
class MenuSurface extends StatelessWidget {
  const MenuSurface({super.key, required this.child, this.maxHeight});

  final Widget child;

  /// Above this the rows scroll.
  final double? maxHeight;

  static const double minWidth = 160;

  static double maxWidthOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width - 2 * Spacing.screen;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final radius = AppShape.of(context).cornerRadius(DesignTokens.menuRadius);
    final height = maxHeight;
    const inset = EdgeInsets.all(DesignTokens.menuPadding);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: minWidth,
        maxWidth: maxWidthOf(context),
      ),
      child: IntrinsicWidth(
        child: Container(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: radius,
            border: Border.all(color: colors.hairline),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(
                  alpha: DesignTokens.menuShadowAlpha,
                ),
                blurRadius: DesignTokens.menuShadowBlur,
                offset: const Offset(0, DesignTokens.menuShadowY),
              ),
            ],
          ),
          // Menus open above the page, outside its Material: without one here
          // plain text falls back to Flutter's yellow-underlined style.
          child: Material(
            type: MaterialType.transparency,
            child: height == null
                ? Padding(padding: inset, child: child)
                : ClipRRect(
                    borderRadius: radius,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: height),
                      child: SingleChildScrollView(
                        padding: inset,
                        child: child,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The single row widget shared by every popup/dropdown: a 48dp row with 12dp
/// at its sides, a reserved 22dp icon slot, a 12dp gap and an [Expanded]
/// label. In a menu of choices ([choice]) the chosen row is tinted, its icon
/// and label take the accent and a tick ends it; the other rows keep the
/// tick's room, so a menu is as wide whatever is chosen.
/// [reserveIconSlot] keeps an empty icon slot when a sibling row has an
/// icon; menus with no icons at all start their labels at the row's padding.
class PopupMenuRow extends StatelessWidget {
  static const double paddingX = DesignTokens.menuItemPaddingX;
  static const double iconGap = DesignTokens.menuItemGap;
  static const double iconSize = DesignTokens.menuIcon;
  static const double height = DesignTokens.menuItemHeight;

  const PopupMenuRow({
    super.key,
    this.itemKey,
    this.icon,
    this.iconWidget,
    this.iconColor,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.color,
    this.selected = false,
    this.choice = false,
    this.reserveIconSlot = true,
    this.highlightColor,
    this.trailing,
  });

  final Key? itemKey;
  final IconData? icon;
  final Widget? iconWidget;
  final Color? iconColor;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final bool selected;

  /// The menu picks one of its rows, so one of them carries the tick.
  final bool choice;
  final bool reserveIconSlot;
  final Color? highlightColor;

  /// Optional text or control (e.g. a count) drawn after the label.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final labelColor = color ?? (selected ? colors.accent : null);
    final showIconSlot = reserveIconSlot || iconWidget != null || icon != null;
    final radius = AppShape.of(context)
        .cornerRadius(DesignTokens.menuItemRadius);
    return Material(
      color: selected ? colors.accentTint : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        key: itemKey,
        borderRadius: radius,
        highlightColor: highlightColor,
        onTap: () {
          Haptics.selection();
          onTap();
        },
        onLongPress: onLongPress == null
            ? null
            : () {
                Haptics.tap();
                onLongPress!();
              },
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: paddingX),
            child: Row(
              children: [
                // A menu with any icon keeps one shared icon edge; a menu
                // with no icons at all starts labels at the 16dp padding.
                if (showIconSlot) ...[
                  SizedBox.square(
                    dimension: iconSize,
                    child:
                        iconWidget ??
                        (icon == null
                            ? null
                            : Icon(
                                icon,
                                size: iconSize,
                                color:
                                    labelColor ??
                                    iconColor ??
                                    colors.textSecondary,
                              )),
                  ),
                  const SizedBox(width: iconGap),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.menuLabelSize,
                      height:
                          DesignTokens.menuLabelLine /
                          DesignTokens.menuLabelSize,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                      color: labelColor ?? colors.textPrimary,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: DesignTokens.menuTrailingGap),
                  trailing!,
                ],
                if (choice) ...[
                  const SizedBox(width: DesignTokens.menuTrailingGap),
                  SizedBox.square(
                    dimension: DesignTokens.menuTick,
                    child: selected
                        ? Icon(
                            AppIcons.check,
                            size: DesignTokens.menuTick,
                            color: labelColor,
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A [MenuSurface] of [PopupItem]s with the fade entrance, used by anchored
/// menus.
class AppPopupPanel extends StatelessWidget {
  static const double minWidth = MenuSurface.minWidth;

  final List<PopupItem> items;

  const AppPopupPanel({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final hasIcons = items.any((i) => i.icon != null || i.iconWidget != null);
    final choice = items.any((i) => i.selected);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(
        context,
        Duration(milliseconds: DesignTokens.menuOpenDuration.toInt()),
      ),
      curve: Motion.ease,
      // Fade only: scaling the card also scales its labels, which reads as
      // a text glitch when the menu opens.
      builder: (context, progress, child) =>
          Opacity(opacity: progress, child: child),
      child: MenuSurface(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in items) ...[
              if (item.dividerBefore) const MenuDivider(),
              PopupMenuRow(
                itemKey: item.itemKey,
                icon: item.icon,
                iconWidget: item.iconWidget,
                color: item.color,
                label: item.label,
                selected: item.selected,
                choice: choice,
                reserveIconSlot: hasIcons,
                highlightColor: colors.selectedFill,
                onTap: item.onTap,
                onLongPress: item.onLongPress,
                trailing: item.value == null
                    ? null
                    : Text(
                        item.value!,
                        semanticsLabel: item.valueLabel,
                        style: AppType.caption.copyWith(
                          color: colors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The line between two groups of a menu's rows.
class MenuDivider extends StatelessWidget {
  const MenuDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: PopupMenuRow.paddingX,
      vertical: Spacing.xs,
    ),
    child: Divider(
      height: 1,
      thickness: 1,
      color: AppColors.of(context).hairline,
    ),
  );
}

/// Places an anchored popup panel once its real size is known: [gap] below
/// [anchor], or [gap] above it when it would cross [bottomLimit] (the top of
/// the floating nav bar). If neither side fits, it is clamped inside
/// [topLimit]..[bottomLimit] so it is never cut off. Horizontally it sits at
/// the right screen gutter, or under the anchor's left edge for [alignLeft].
///
/// With [centerOnAnchor] (a long press at a point: [anchor] is that point as
/// an empty rect) the panel is instead centred horizontally on the anchor and
/// clamped to [edgeMargin] on both sides; the vertical rule is unchanged.
@visibleForTesting
class PopupMenuPlacement extends SingleChildLayoutDelegate {
  const PopupMenuPlacement({
    required this.anchor,
    required this.gap,
    required this.topLimit,
    required this.bottomLimit,
    required this.edgeMargin,
    required this.alignLeft,
    this.centerOnAnchor = false,
  });

  final Rect anchor;
  final double gap;
  final double topLimit;
  final double bottomLimit;
  final double edgeMargin;
  final bool alignLeft;
  final bool centerOnAnchor;

  /// Whether a panel of [height] opens above its anchor.
  bool opensAbove(double height) {
    final below = anchor.bottom + gap + height;
    if (below <= bottomLimit) return false;
    final roomAbove = anchor.top - gap - topLimit;
    final roomBelow = bottomLimit - (anchor.bottom + gap);
    return roomAbove >= height || roomAbove > roomBelow;
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var top = opensAbove(childSize.height)
        ? anchor.top - gap - childSize.height
        : anchor.bottom + gap;
    final maxTop = math.max(topLimit, bottomLimit - childSize.height);
    top = top.clamp(topLimit, maxTop);
    if (centerOnAnchor) {
      final maxLeft = math.max(
        edgeMargin,
        size.width - edgeMargin - childSize.width,
      );
      final centred = anchor.center.dx - childSize.width / 2;
      return Offset(centred.clamp(edgeMargin, maxLeft), top);
    }
    final left = alignLeft
        ? math.min(anchor.left, size.width - edgeMargin - childSize.width)
        : size.width - edgeMargin - childSize.width;
    return Offset(math.max(edgeMargin, left), top);
  }

  @override
  bool shouldRelayout(PopupMenuPlacement old) =>
      old.anchor != anchor ||
      old.gap != gap ||
      old.topLimit != topLimit ||
      old.bottomLimit != bottomLimit ||
      old.edgeMargin != edgeMargin ||
      old.alignLeft != alignLeft ||
      old.centerOnAnchor != centerOnAnchor;
}

/// A tiny handle that lets a parent open or close an [AppPopupMenu] without
/// tapping its button (for example a long-press on a card). The menu still
/// owns its overlay, dismissal and lifecycle; this only forwards the two
/// actions while the menu is mounted.
class AppPopupMenuController {
  void Function(Offset? globalPosition)? _open;
  VoidCallback? _close;

  bool get isAttached => _open != null;

  /// Opens the menu. With [globalPosition] (a long press) the panel is
  /// anchored to that point instead of the menu's own button box.
  void open({Offset? globalPosition}) => _open?.call(globalPosition);
  void close() => _close?.call();
}

/// Anchored overflow button. The button keeps a selectedFill circle while the
/// popup is open, and a tap outside dismisses it.
class AppPopupMenu extends StatefulWidget {
  const AppPopupMenu({
    super.key,
    required this.items,
    this.buttonKey,
    this.tooltip = 'More',
    this.icon = AppIcons.moreVertical,
    this.iconSize = DesignTokens.menuDots,
    this.buttonBuilder,
    this.tapSize,
    this.edgeMargin = Spacing.screen,
    this.alignLeft = false,
    this.controller,
  });

  final List<PopupItem> items;
  final Key? buttonKey;
  final String tooltip;
  final IconData icon;
  final double iconSize;

  /// Custom trigger (e.g. the Home account glyph). Receives the open state
  /// and the toggle callback so every menu can share this widget's lifecycle.
  final Widget Function(BuildContext context, bool open, VoidCallback toggle)?
  buttonBuilder;

  final double? tapSize;
  final double edgeMargin;

  /// Anchor the panel under the button's left edge (default: screen gutter
  /// on the right). Used by the receipt menu beside a left-aligned title.
  final bool alignLeft;

  /// Optional external open/close handle (long-press on a card).
  final AppPopupMenuController? controller;

  @override
  State<AppPopupMenu> createState() => _AppPopupMenuState();
}

/// An open menu, as a page of its own above the screen, so Android's Back
/// closes the menu and nothing else. It draws its own scrim.
class _MenuRoute extends PopupRoute<void> {
  // The keyboard and its field stay as they were.
  _MenuRoute(this.builder) : super(requestFocus: false);

  final WidgetBuilder builder;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => false;
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildPage(BuildContext context, _, _) => builder(context);
}

class _AppPopupMenuState extends State<AppPopupMenu> {
  _MenuRoute? _route;
  bool _open = false;
  late final void Function(Offset?) _openCallback = _openMenu;
  late final VoidCallback _closeCallback = _close;

  @override
  void initState() {
    super.initState();
    _attachController(widget.controller);
  }

  @override
  void didUpdateWidget(covariant AppPopupMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detachController(oldWidget.controller);
      _attachController(widget.controller);
    }
  }

  void _attachController(AppPopupMenuController? controller) {
    if (controller == null) return;
    controller._open = _openCallback;
    controller._close = _closeCallback;
  }

  void _detachController(AppPopupMenuController? controller) {
    if (controller == null) return;
    if (controller._open == _openCallback) {
      controller._open = null;
      controller._close = null;
    }
  }

  @override
  void dispose() {
    _detachController(widget.controller);
    final route = _route;
    _route = null;
    if (route != null) {
      // The page is being taken down: the navigator can't change until after.
      WidgetsBinding.instance.addPostFrameCallback((_) => _remove(route));
    }
    super.dispose();
  }

  void _remove(_MenuRoute route) {
    if (route.isActive) route.navigator!.removeRoute(route);
  }

  void _close() {
    final route = _route;
    if (route == null) return;
    _closed(route);
    _remove(route);
  }

  void _closed(_MenuRoute route) {
    if (_route != route) return;
    _route = null;
    if (mounted) setState(() => _open = false);
  }

  void _openMenu([Offset? point]) {
    if (_route != null) return;
    final box = context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final anchor = point == null
        ? origin & box.size
        : Rect.fromLTWH(point.dx, point.dy, 0, 0);
    final colors = AppColors.of(context);
    final media = MediaQuery.of(context);
    final view = View.of(context);
    // The panel may never reach under the status bar or the floating nav
    // capsule. It opens 8dp below its anchor, or 8dp above it when the room
    // below is too short; the card itself hugs its widest row.
    // Inside the screens MediaQuery's top padding is already consumed by the
    // shell, so the real status bar inset comes from the view itself.
    final statusBar = math.max(
      media.padding.top,
      view.viewPadding.top / view.devicePixelRatio,
    );
    final topLimit = statusBar + widget.edgeMargin;
    // Same clearance the tab lists keep for the nav capsule, minus their
    // extra breathing room: the menu may come right down to the capsule.
    final navReserve = math.max(
      tabScrollBottomPadding(context) - DesignTokens.navScrollPad,
      media.padding.bottom,
    );
    final bottomLimit = media.size.height - navReserve - DesignTokens.menuGap;
    final route = _MenuRoute(
      (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: ColoredBox(
                color: colors.shadow.withValues(
                  alpha: DesignTokens.menuScrimAlpha,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: PopupMenuPlacement(
                anchor: anchor,
                gap: DesignTokens.menuGap,
                topLimit: topLimit,
                bottomLimit: bottomLimit,
                edgeMargin: widget.edgeMargin,
                alignLeft: widget.alignLeft,
                centerOnAnchor: point != null,
              ),
              child: AppPopupPanel(
                items: [
                  for (final item in widget.items)
                    PopupItem(
                      icon: item.icon,
                      iconWidget: item.iconWidget,
                      itemKey: item.itemKey,
                      label: item.label,
                      color: item.color,
                      dividerBefore: item.dividerBefore,
                      selected: item.selected,
                      value: item.value,
                      valueLabel: item.valueLabel,
                      onLongPress: item.onLongPress == null
                          ? null
                          : () {
                              _close();
                              item.onLongPress!();
                            },
                      onTap: () {
                        _close();
                        item.onTap();
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    _route = route;
    // Back, or anything else that pops it, ends here too.
    unawaited(Navigator.of(context).push(route).then((_) => _closed(route)));
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final toggle = _open ? _close : () => _openMenu();
    final builder = widget.buttonBuilder;
    if (builder != null) return builder(context, _open, toggle);

    final colors = AppColors.of(context);
    final tap = math.max(
      widget.tapSize ?? DesignTokens.menuDotsTap,
      Sizes.minTap,
    );
    return SizedBox(
      width: tap,
      height: tap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: AppIconLiterals.popupMenuVisual,
            height: AppIconLiterals.popupMenuVisual,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _open ? colors.selectedFill : null,
            ),
          ),
          Positioned.fill(
            child: IconButton(
              key: widget.buttonKey,
              tooltip: widget.tooltip,
              onPressed: toggle,
              padding: EdgeInsets.zero,
              constraints: BoxConstraints(minWidth: tap, minHeight: tap),
              icon: Icon(
                widget.icon,
                size: widget.iconSize,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The one short-list chooser (Camera / Gallery, a currency, who paid): a
/// bottom sheet of [ChooserRow]s under [title]. A row's [PopupItem.onTap] runs
/// first; the sheet then closes unless the callback already popped it.
Future<void> showPopupChooser(
  BuildContext context, {
  required String title,
  required List<PopupItem> items,
}) => showPopupChoice<void>(context: context, title: title, items: items);

/// [showPopupChooser] returning the value a row popped with.
Future<T?> showPopupChoice<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<PopupItem> items,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (sheet) => FormSheetShell(
      title: title,
      subtitle: subtitle,
      footer: null,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              thickness: 1,
              color: AppColors.of(sheet).hairline,
            ),
          ChooserRow(item: items[i]),
        ],
      ],
    ),
  );
}

/// One 52dp row of a chooser sheet: the optional icon, the label and a tick on
/// the current one.
class ChooserRow extends StatelessWidget {
  const ChooserRow({super.key, required this.item});

  static const double height = 52;

  final PopupItem item;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = item.color ?? colors.textPrimary;
    final icon =
        item.iconWidget ??
        (item.icon == null
            ? null
            : Icon(
                item.icon,
                size: PopupMenuRow.iconSize,
                color: item.color ?? colors.textSecondary,
              ));
    void close() {
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) Navigator.of(context).pop();
    }

    return Semantics(
      button: true,
      selected: item.selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: item.itemKey,
          onTap: () {
            Haptics.selection();
            item.onTap();
            if (context.mounted) close();
          },
          onLongPress: item.onLongPress == null
              ? null
              : () {
                  Haptics.tap();
                  close();
                  item.onLongPress!();
                },
          child: ConstrainedBox(
            // Large text grows the row.
            constraints: const BoxConstraints(minHeight: height),
            child: Row(
              children: [
                if (icon != null) ...[
                  SizedBox.square(
                    dimension: PopupMenuRow.iconSize,
                    child: icon,
                  ),
                  const SizedBox(width: PopupMenuRow.iconGap),
                ],
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(fontSize: 16, color: ink),
                  ),
                ),
                if (item.selected) ...[
                  const SizedBox(width: PopupMenuRow.iconGap),
                  Icon(
                    AppIcons.check,
                    size: PopupMenuRow.iconSize,
                    color: colors.accent,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
