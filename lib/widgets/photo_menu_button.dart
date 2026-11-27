// photo_menu_button.dart -- three-dots menu for the Photo tab
// (Take photo / Gallery / Remove photo). It uses the same anchored card and
// shared row as the Home overflow menu; only the round trigger is bespoke.
import 'package:flutter/material.dart';

import '../theme/palette.dart';
import 'popup_menu.dart';

enum PhotoAction { camera, gallery, remove }

class PhotoMenuButton extends StatelessWidget {
  const PhotoMenuButton({
    super.key,
    required this.onSelected,
    this.hasPhoto = true,
  });

  final ValueChanged<PhotoAction> onSelected;
  final bool hasPhoto; // Remove is shown only when a photo is set

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppPopupMenu(
      buttonBuilder: (ctx, open, toggle) => SizedBox(
        width: 40,
        height: 40,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: toggle,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: open ? colors.selectedFill : colors.surface2,
                border: Border.all(color: colors.cardBorder),
              ),
              child: Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
      items: [
        PopupItem(
          icon: Icons.photo_camera_outlined,
          label: 'Take photo',
          onTap: () => onSelected(PhotoAction.camera),
        ),
        PopupItem(
          icon: Icons.photo_library_outlined,
          label: 'Gallery',
          onTap: () => onSelected(PhotoAction.gallery),
        ),
        if (hasPhoto)
          PopupItem(
            icon: Icons.delete_outline_rounded,
            label: 'Remove photo',
            color: colors.expense,
            dividerBefore: true,
            onTap: () => onSelected(PhotoAction.remove),
          ),
      ],
    );
  }
}
