import 'package:flutter/material.dart';
import '../theme/app_icons.dart';

import 'popup_menu.dart';

/// Home's overflow menu. It is a thin adapter over [AppPopupMenu] so the
/// Home 3-dots menu, the account picker and every other anchored menu share
/// one card, one animation and one scrim.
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
  @override
  Widget build(BuildContext context) {
    return AppPopupMenu(
      buttonKey: widget.buttonKey,
      tapSize: widget.tapSize,
      items: [
        PopupItem(
          icon: AppIcons.customize,
          label: 'Edit home',
          onTap: widget.onEditHome,
        ),
        PopupItem(icon: AppIcons.sync, label: 'Sync now', onTap: widget.onSync),
        PopupItem(
          icon: Icons.document_scanner_outlined,
          label: 'Scan messages',
          onTap: widget.onScanMessages,
        ),
        PopupItem(
          icon: Icons.computer_outlined,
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
