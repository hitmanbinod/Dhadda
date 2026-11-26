import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Overflow menu for the Home bar. The button keeps a selectedFill circle
/// while the anchored popup is open.
class HomeMoreMenu extends StatefulWidget {
  const HomeMoreMenu({
    super.key,
    required this.onEditHome,
    required this.onSync,
    required this.onScanMessages,
    required this.onLinkToPc,
    required this.onSettings,
    this.buttonKey,
    this.tapSize,
  });

  /// Key for the visible button; the collapsed-bar copy stays unkeyed.
  final Key? buttonKey;

  /// Defaults to the general 48dp target; Home's 44dp header passes 44.
  final double? tapSize;

  final VoidCallback onEditHome;
  final VoidCallback onSync;
  final VoidCallback onScanMessages;
  final VoidCallback onLinkToPc;
  final VoidCallback onSettings;

  @override
  State<HomeMoreMenu> createState() => _HomeMoreMenuState();
}

class _HomeMoreMenuState extends State<HomeMoreMenu> {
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
    final screen = MediaQuery.sizeOf(context);
    final left = (origin.dx + box.size.width - DesignTokens.menuWidth).clamp(
      0.0,
      screen.width - DesignTokens.menuWidth,
    );
    final top = origin.dy + box.size.height + DesignTokens.menuGap;
    final entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
            ),
          ),
          Positioned(left: left, top: top, child: _panel(context)),
        ],
      ),
    );
    Overlay.of(context).insert(entry);
    _entry = entry;
    setState(() => _open = true);
  }

  Widget _panel(BuildContext context) {
    final colors = AppColors.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(
        context,
        Duration(milliseconds: DesignTokens.menuOpenDuration.toInt()),
      ),
      curve: Motion.ease,
      builder: (context, progress, _) {
        final scale =
            DesignTokens.menuScaleBegin +
            (1 - DesignTokens.menuScaleBegin) * progress;
        return Transform(
          alignment: Alignment.topRight,
          transform: Matrix4.diagonal3Values(scale, scale, 1),
          child: Opacity(
            opacity: progress,
            child: Container(
              width: DesignTokens.menuWidth,
              padding: const EdgeInsets.all(DesignTokens.menuPadding),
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
                  _item(
                    colors,
                    Icons.dashboard_customize_outlined,
                    'Edit home',
                    widget.onEditHome,
                  ),
                  _item(colors, Icons.sync, 'Sync now', widget.onSync),
                  _item(
                    colors,
                    Icons.document_scanner_outlined,
                    'Scan messages',
                    widget.onScanMessages,
                  ),
                  _item(
                    colors,
                    Icons.computer_outlined,
                    'Link to PC',
                    widget.onLinkToPc,
                  ),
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
                  _item(colors, Icons.tune, 'Settings', widget.onSettings),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _item(
    AppColors colors,
    IconData icon,
    String label,
    VoidCallback action,
  ) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(DesignTokens.menuItemRadius),
        onTap: () {
          Haptics.selection();
          _close();
          action();
        },
        child: SizedBox(
          height: DesignTokens.menuItemHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: DesignTokens.menuItemPaddingX,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: DesignTokens.menuIcon,
                  color: colors.textSecondary,
                ),
                const SizedBox(width: DesignTokens.menuItemGap),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.menuLabelSize,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
        tooltip: 'More',
        onPressed: _toggle,
        icon: Icon(
          Icons.more_vert,
          size: DesignTokens.menuDots,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  void _toggle() => _open ? _close() : _openMenu();
}
