// photo_menu_button.dart -- three-dots menu for the Photo tab (Take photo / Gallery / Remove photo).
// If the project already has the shared AppPopupMenu, reuse its styling; otherwise this widget is self-contained.
import 'package:flutter/material.dart';

enum PhotoAction { camera, gallery, remove }

class PhotoMenuButton extends StatelessWidget {
  const PhotoMenuButton({super.key, required this.onSelected, this.hasPhoto = true});
  final ValueChanged<PhotoAction> onSelected;
  final bool hasPhoto; // Remove is shown only when a photo is set

  PopupMenuEntry<PhotoAction> _item(BuildContext context, IconData icon, String label, PhotoAction a, {bool destructive = false}) {
    final cs = Theme.of(context).colorScheme;
    final color = destructive ? cs.error : cs.onSurface;
    return PopupMenuItem<PhotoAction>(
      value: a,
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopupMenuButton<PhotoAction>(
      tooltip: 'Photo options',
      onSelected: onSelected,
      // PopupMenuButton wraps a custom child in an InkWell. Without a radius
      // its rectangular highlight draws a square around the round button.
      borderRadius: BorderRadius.circular(20),
      splashRadius: 20,
      offset: const Offset(0, 44),
      elevation: 8,
      constraints: const BoxConstraints(minWidth: 0),
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: cs.outlineVariant)),
      itemBuilder: (ctx) => [
        _item(ctx, Icons.photo_camera_outlined, 'Take photo', PhotoAction.camera),
        _item(ctx, Icons.photo_library_outlined, 'Gallery', PhotoAction.gallery),
        if (hasPhoto) const PopupMenuDivider(height: 1),
        if (hasPhoto) _item(ctx, Icons.delete_outline_rounded, 'Remove photo', PhotoAction.remove, destructive: true),
      ],
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(shape: BoxShape.circle, color: cs.onSurface.withOpacity(0.06), border: Border.all(color: cs.outlineVariant)),
        child: Icon(Icons.more_vert_rounded, size: 20, color: cs.onSurface),
      ),
    );
  }
}
