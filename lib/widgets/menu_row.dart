import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'popup_menu.dart';
import 'row_menu.dart';
import 'settings_row.dart';

/// One list row that ends in a three-dots menu: a 40dp tile, a title, an
/// optional caption and the [RowMenu]. 56dp tall. A tap runs [onTap] (usually
/// Edit); the row is one node for screen readers, named [semanticLabel].
/// Payment methods, linked PCs and QR cards all use it.
class MenuRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final List<PopupItem> menu;
  final String menuTooltip;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// Greys the title (an archived or inactive row).
  final bool dimmed;

  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.menu,
    this.iconColor,
    this.subtitle,
    this.menuTooltip = 'More',
    this.onTap,
    this.semanticLabel,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.only(left: Spacing.lg),
        child: Row(
          children: [
            ExcludeSemantics(
              child: SettingsIconBadge(icon, color: iconColor),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontWeight: FontWeight.w500,
                      color: dimmed ? colors.textSecondary : colors.textPrimary,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            RowMenu(items: menu, tooltip: menuTooltip),
          ],
        ),
      ),
    );
    return Semantics(
      label: semanticLabel,
      container: true,
      button: onTap != null,
      onTap: onTap,
      child: onTap == null
          ? body
          // The Semantics above is the one node; the ripple has none.
          : ExcludeSemantics(
              child: InkWell(onTap: onTap, child: body),
            ),
    );
  }
}
