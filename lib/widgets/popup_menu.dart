import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// One row of [AppPopupMenu] / [AppPopupPanel]. [color] overrides both the
/// icon and the label (used for destructive actions); [tag] draws a small
/// trailing badge; [dividerBefore] inserts the menu hairline above the row.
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
  final String? tag;
  final bool dividerBefore;
  final bool selected;

  const PopupItem({
    this.icon,
    this.iconWidget,
    this.itemKey,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.color,
    this.tag,
    this.dividerBefore = false,
    this.selected = false,
  });
}

/// The popup surface itself: surface2 card, card-border, quiet shadow and the
/// same scale/fade entrance as the Home overflow menu. Reused by anchored
/// menus and by [showPopupChooser].
class AppPopupPanel extends StatelessWidget {
  /// Card hugs its widest row, clamped to [minWidth, screen width - 32].
  /// These row metrics are local so the shared tokens stay untouched.
  static const double minWidth = 160;
  static const double rowPaddingX = 16;
  static const double iconGap = 12;

  final List<PopupItem> items;

  const AppPopupPanel({
    super.key,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxWidth = MediaQuery.sizeOf(context).width - 2 * AppSpacing.popupEdge;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(
        context,
        Duration(milliseconds: DesignTokens.menuOpenDuration.toInt()),
      ),
      curve: Motion.ease,
      builder: (context, progress, _) {
        final scale = DesignTokens.menuScaleBegin +
            (1 - DesignTokens.menuScaleBegin) * progress;
        return Transform(
          alignment: Alignment.topRight,
          transform: Matrix4.diagonal3Values(scale, scale, 1),
          child: Opacity(
            opacity: progress,
            // The card is exactly as wide as its widest row, clamped to the
            // screen. Rows stay full width and left aligned via stretch.
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: minWidth,
                maxWidth: maxWidth,
              ),
              child: IntrinsicWidth(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: DesignTokens.menuPadding,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface2,
                    borderRadius: BorderRadius.circular(DesignTokens.menuRadius),
                    border: Border.all(color: colors.cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow.withValues(
                          alpha: DesignTokens.menuShadowAlpha,
                        ),
                        blurRadius: DesignTokens.menuShadowBlur,
                        offset: Offset(0, DesignTokens.menuShadowY),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in items) ...[
                        if (item.dividerBefore)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: DesignTokens.menuGap,
                            ),
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: colors.hairline,
                            ),
                          ),
                        _row(colors, item),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _row(AppColors colors, PopupItem item) {
    // Selection is shown only by the accent label at weight 600; the icon
    // stays neutral (except an explicitly destructive colour).
    final labelColor = item.color ?? (item.selected ? colors.accent : null);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: item.itemKey,
        borderRadius: BorderRadius.circular(DesignTokens.menuItemRadius),
        highlightColor: colors.selectedFill,
        onTap: () {
          Haptics.selection();
          item.onTap();
        },
        onLongPress: item.onLongPress == null
            ? null
            : () {
                Haptics.tap();
                item.onLongPress!();
              },
        child: SizedBox(
          height: DesignTokens.menuItemHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: rowPaddingX,
            ),
            child: Row(
              children: [
                if (item.iconWidget != null)
                  SizedBox.square(
                    dimension: DesignTokens.menuIcon,
                    child: item.iconWidget!,
                  )
                else
                  Icon(
                    item.icon ?? Icons.circle_outlined,
                    size: DesignTokens.menuIcon,
                    color: item.color ?? colors.textSecondary,
                  ),
                const SizedBox(width: iconGap),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.menuLabelSize,
                      fontWeight:
                          item.selected ? FontWeight.w600 : FontWeight.w500,
                      color: labelColor ?? colors.textPrimary,
                    ),
                  ),
                ),
                if (item.tag != null) ...[
                  const SizedBox(width: DesignTokens.detailsSoonTagGap),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.field,
                      borderRadius: BorderRadius.circular(
                        DesignTokens.detailsSoonTagRadius,
                      ),
                    ),
                    child: Text(
                      item.tag!,
                      style: AppType.caption.copyWith(
                        fontSize: DesignTokens.detailsSoonTagSize,
                        color: colors.textSecondary,
                      ),
                    ),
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

/// Anchored overflow button. The button keeps a selectedFill circle while the
/// popup is open, and a tap outside dismisses it.
class AppPopupMenu extends StatefulWidget {
  const AppPopupMenu({
    super.key,
    required this.items,
    this.buttonKey,
    this.tooltip = 'More',
    this.icon = Icons.more_vert,
    this.iconSize = DesignTokens.menuDots,
    this.buttonBuilder,
    this.tapSize,
    this.edgeMargin = AppSpacing.popupEdge,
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

  @override
  State<AppPopupMenu> createState() => _AppPopupMenuState();
}

class _AppPopupMenuState extends State<AppPopupMenu> {
  OverlayEntry? _entry;
  bool _open = false;

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted) setState(() => _open = false);
  }

  void _openMenu() {
    if (_entry != null) return;
    final box = context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final colors = AppColors.of(context);
    // Every anchored menu is right-aligned to the screen gutter (16dp) and
    // sits 8dp below its button; the card itself hugs its widest row.
    final top = origin.dy + box.size.height + DesignTokens.menuGap;
    final entry = OverlayEntry(
      builder: (context) => Stack(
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
          Positioned(
            right: widget.edgeMargin,
            top: top,
            child: AppPopupPanel(
              items: [
                for (final item in widget.items)
                  PopupItem(
                    icon: item.icon,
                    iconWidget: item.iconWidget,
                    itemKey: item.itemKey,
                    label: item.label,
                    color: item.color,
                    tag: item.tag,
                    dividerBefore: item.dividerBefore,
                    selected: item.selected,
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
        ],
      ),
    );
    Overlay.of(context).insert(entry);
    _entry = entry;
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final toggle = _open ? _close : _openMenu;
    final builder = widget.buttonBuilder;
    if (builder != null) return builder(context, _open, toggle);

    final colors = AppColors.of(context);
    final tap = widget.tapSize ?? DesignTokens.menuDotsTap;
    return Container(
      width: tap,
      height: tap,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _open ? colors.selectedFill : null,
      ),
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
    );
  }
}

/// A small centred popup with the same surface as [AppPopupMenu], used for
/// choosers (Camera / Gallery) that are not anchored to a bar button.
Future<void> showPopupChooser(
  BuildContext context, {
  required List<PopupItem> items,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
      child: AppPopupPanel(items: items),
    ),
  );
}
