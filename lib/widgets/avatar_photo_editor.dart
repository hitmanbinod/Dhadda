import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/palette.dart';
import 'avatar_photo_stub.dart' if (dart.library.io) 'avatar_photo_io.dart';
import 'photo_crop.dart';

/// How the photo sits in the circle.
typedef AvatarFraming = PhotoFraming;

const AvatarFraming kAvatarUnframed = kUnframed;

/// The profile photo as [framing] places it, in a square of [size].
class AvatarPhotoFrame extends StatelessWidget {
  const AvatarPhotoFrame({
    super.key,
    required this.path,
    required this.framing,
  });

  static const double size = 180;

  final String path;
  final ValueListenable<AvatarFraming> framing;

  @override
  Widget build(BuildContext context) => PhotoFrame(
    image: avatarPhotoProvider(path),
    framing: framing,
    size: size,
  );
}

/// Photo tab editor: the shared [PhotoCrop] in a 180dp circle with the accent
/// ring. The photo always fills the circle, which [AvatarPhotoEditorState
/// .exportPng] renders to a 512x512 PNG.
class AvatarPhotoEditor extends StatefulWidget {
  const AvatarPhotoEditor({
    super.key,
    required this.path,
    required this.framing,
    this.menuButton,
  });

  final String path;

  /// Read and changed here; the sheet's own preview follows it.
  final ValueNotifier<AvatarFraming> framing;

  /// Overlaid at the right edge of the preview row, aligned with the top of
  /// the preview circle. It cannot widen the sheet because the row is a
  /// full-width Stack.
  final Widget? menuButton;

  @override
  State<AvatarPhotoEditor> createState() => AvatarPhotoEditorState();
}

class AvatarPhotoEditorState extends State<AvatarPhotoEditor> {
  static const double _size = AvatarPhotoFrame.size;

  final _boundary = GlobalKey();

  /// Renders exactly what is visible in the circle to a 512x512 PNG and
  /// returns its app-private path (empty on platforms without file storage).
  Future<String> exportPng() async {
    final context = _boundary.currentContext;
    if (context == null ||
        context.findRenderObject() is! RenderRepaintBoundary) {
      return '';
    }
    final boundary = context.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 512 / _size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return '';
    final Uint8List png = bytes.buffer.asUint8List();
    return saveAvatarPng(png);
  }

  @override
  Widget build(BuildContext context) => PhotoCrop(
    image: avatarPhotoProvider(widget.path),
    framing: widget.framing,
    size: _size,
    keyPrefix: 'avatar',
    frame: (context, crop) => SizedBox(
      width: double.infinity,
      height: _size + 8,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: _size + 8,
            height: _size + 8,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.of(context).accent, width: 2),
            ),
            child: SizedBox.square(
              dimension: _size,
              child: RepaintBoundary(
                key: _boundary,
                child: ClipOval(child: crop),
              ),
            ),
          ),
          if (widget.menuButton != null)
            Align(alignment: Alignment.topRight, child: widget.menuButton!),
        ],
      ),
    ),
  );
}
