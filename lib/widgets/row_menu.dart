import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'popup_menu.dart';

/// The three-dots at the end of a list row: a 48dp target holding the shared
/// popup menu. Rows that have one (payment methods, linked PCs, QR cards)
/// open it with this widget, never a private copy.
class RowMenu extends StatelessWidget {
  final List<PopupItem> items;
  final Key? buttonKey;
  final String tooltip;

  const RowMenu({
    super.key,
    required this.items,
    this.buttonKey,
    this.tooltip = 'More',
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppPopupMenu(
      items: items,
      tooltip: tooltip,
      buttonBuilder: (context, open, toggle) => SizedBox.square(
        dimension: Sizes.minTap,
        child: IconButton(
          key: buttonKey,
          tooltip: tooltip,
          onPressed: toggle,
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            backgroundColor: open ? colors.selectedFill : null,
          ),
          icon: Icon(
            AppIcons.moreVertical,
            size: 24,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
