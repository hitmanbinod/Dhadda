// photo_menu_button.dart -- three-dots menu for the Photo tab
// (Take photo / Gallery / Remove photo). It uses the same anchored card and
// shared row as the Home overflow menu; only the round trigger is bespoke.
import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';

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
        width: AppIconLiterals.photoMenuTap,
        height: AppIconLiterals.photoMenuTap,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppIconLiterals.photoMenuVisual / 2),
            onTap: toggle,
            child: Center(
              child: Container(
                width: AppIconLiterals.photoMenuVisual,
                height: AppIconLiterals.photoMenuVisual,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: open ? colors.selectedFill : colors.surface2,
                  border: Border.all(color: colors.cardBorder),
                ),
                child: Icon(
                  AppIcons.moreVertical,
                  size: 20,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
      items: [
        PopupItem(
          icon: AppIcons.camera,
          label: 'Take photo',
          onTap: () => onSelected(PhotoAction.camera),
        ),
        PopupItem(
          icon: AppIcons.gallery,
          label: 'Gallery',
          onTap: () => onSelected(PhotoAction.gallery),
        ),
        if (hasPhoto)
          PopupItem(
            icon: AppIcons.delete,
            label: 'Remove photo',
            color: colors.expense,
            dividerBefore: true,
            onTap: () => onSelected(PhotoAction.remove),
          ),
      ],
    );
  }
}
