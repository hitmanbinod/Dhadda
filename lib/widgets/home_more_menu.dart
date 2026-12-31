import 'package:flutter/material.dart';

import '../store.dart';
import '../theme/app_icons.dart';

import '../theme/top_bar_tokens.dart';
import 'popup_menu.dart';
import 'profile_avatar.dart';
import 'top_bar_action.dart';

/// Home's overflow menu. It is a thin adapter over [AppPopupMenu] so the
/// Home 3-dots menu, the account picker and every other anchored menu share
/// one card, one animation and one scrim.
class HomeMoreMenu extends StatefulWidget {
  const HomeMoreMenu({
    super.key,
    required this.onEditHome,
    required this.onPlan,
    required this.onQrCards,
    required this.onScanMessages,
    required this.onLinkToPc,
    required this.onSettings,
    this.buttonKey,
    this.height = TopBarTokens.actionTap,
    this.toCheck = 0,
    this.avatarStore,
  });

  /// When set, the button is the account avatar instead of the 3 dots: Home's
  /// scrolled bar ends on the avatar like every other tab.
  final ExpenseStore? avatarStore;

  /// Messages waiting for review, shown on "Check payments" when above 0.
  final int toCheck;

  final Key? buttonKey;

  /// Home's 44dp header passes 44.
  final double height;

  final VoidCallback onEditHome;
  final VoidCallback onPlan;

  /// Opens the pinned QR cards. Syncing is a pull on Home (and the web
  /// follows live), so the menu has no Sync item.
  final VoidCallback onQrCards;
  final VoidCallback onScanMessages;
  final VoidCallback onLinkToPc;
  final VoidCallback onSettings;

  @override
  State<HomeMoreMenu> createState() => _HomeMoreMenuState();
}

class _HomeMoreMenuState extends State<HomeMoreMenu> {
  @override
  Widget build(BuildContext context) {
    final avatarStore = widget.avatarStore;
    return AppPopupMenu(
      buttonBuilder: (context, open, toggle) => avatarStore != null
          ? AccountAvatarButton(
              key: widget.buttonKey,
              store: avatarStore,
              onTap: toggle,
              tooltip: 'More',
              semanticLabel: 'More',
            )
          : TopBarAction(
              key: widget.buttonKey,
              tooltip: 'More',
              icon: AppIcons.moreVertical,
              onPressed: toggle,
              open: open,
              height: widget.height,
            ),
      items: [
        PopupItem(
          icon: AppIcons.customize,
          label: 'Edit home',
          onTap: widget.onEditHome,
        ),
        PopupItem(icon: AppIcons.plan, label: 'Plan', onTap: widget.onPlan),
        PopupItem(
          icon: AppIcons.qr,
          label: 'QR cards',
          onTap: widget.onQrCards,
        ),
        PopupItem(
          icon: AppIcons.checklist,
          label: 'Check payments',
          value: widget.toCheck > 0 ? '${widget.toCheck}' : null,
          valueLabel: '${widget.toCheck} to check',
          onTap: widget.onScanMessages,
        ),
        PopupItem(
          icon: AppIcons.computer,
          label: 'Link to PC',
          onTap: widget.onLinkToPc,
        ),
        PopupItem(
          icon: AppIcons.filter,
          label: 'Settings',
          dividerBefore: true,
          onTap: widget.onSettings,
        ),
      ],
    );
  }
}
