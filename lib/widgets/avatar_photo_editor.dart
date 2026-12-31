import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'avatar_photo_stub.dart'
    if (dart.library.io) 'avatar_photo_io.dart';

/// Photo tab editor. A 180dp circular crop with the accent ring, an
/// InteractiveViewer underneath (pan + pinch, 1x-4x) and a zoom slider.
/// The visible circle is rendered to a 512x512 PNG by [exportPng].
class AvatarPhotoEditor extends StatefulWidget {
  const AvatarPhotoEditor({
    super.key,
    required this.path,
    required this.scale,
    required this.offsetX,
    required this.offsetY,
    required this.onFramingChanged,
    this.menuButton,
  });

  final String path;
  final double scale;
  final double offsetX;
  final double offsetY;
  final void Function(double scale, double dx, double dy) onFramingChanged;

  /// Overlaid at the right edge of the preview row, aligned with the top of
  /// the preview circle. It cannot widen the sheet because the row is a
  /// full-width Stack.
  final Widget? menuButton;

  @override
  State<AvatarPhotoEditor> createState() => AvatarPhotoEditorState();
}

class AvatarPhotoEditorState extends State<AvatarPhotoEditor> {
  static const double _size = 180;
  static const double _maxScale = 4;

  final _boundary = GlobalKey();
  late final TransformationController _controller;
  late double _zoom;

  @override
  void initState() {
    super.initState();
    _zoom = widget.scale.clamp(1.0, _maxScale);
    _controller = TransformationController(
      Matrix4.diagonal3Values(_zoom, _zoom, 1)
        ..setTranslationRaw(widget.offsetX, widget.offsetY, 0),
    );
  }

  @override
  void didUpdateWidget(covariant AvatarPhotoEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _zoom = 1;
      _controller.value = Matrix4.identity();
      widget.onFramingChanged(1, 0, 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setZoom(double value) {
    final next = value.clamp(1.0, _maxScale);
    final matrix = _controller.value;
    final dx = matrix[12];
    final dy = matrix[13];
    setState(() => _zoom = next);
    _controller.value = Matrix4.diagonal3Values(next, next, 1)
      ..setTranslationRaw(dx, dy, 0);
    widget.onFramingChanged(next, dx, dy);
  }

  void _readInteraction() {
    final matrix = _controller.value;
    final scale = matrix.getMaxScaleOnAxis().clamp(1.0, _maxScale);
    setState(() => _zoom = scale);
    widget.onFramingChanged(scale, matrix[12], matrix[13]);
  }

  /// Renders exactly what is visible in the circle to a 512x512 PNG and
  /// returns its app-private path (empty on platforms without file storage).
  Future<String> exportPng() async {
    final context = _boundary.currentContext;
    if (context == null || context.findRenderObject() is! RenderRepaintBoundary) {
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
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          height: _size + 8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Container(
                  width: _size + 8,
                  height: _size + 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.accent, width: 2),
                  ),
                  child: Center(
                    child: RepaintBoundary(
                      key: _boundary,
                      child: ClipOval(
                        child: SizedBox(
                          width: _size,
                          height: _size,
                          child: InteractiveViewer(
                            transformationController: _controller,
                            minScale: 1,
                            maxScale: _maxScale,
                            onInteractionEnd: (_) => _readInteraction(),
                            child: Image(
                              image: avatarPhotoProvider(widget.path),
                              width: _size,
                              height: _size,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.menuButton != null)
                Align(
                  alignment: Alignment.topRight,
                  child: widget.menuButton!,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.headingToCard),
        Row(
          children: [
            IconButton(
              key: const Key('avatar-zoom-out'),
              tooltip: 'Zoom out',
              onPressed: () => _setZoom(_zoom - 0.25),
              icon: Icon(AppIcons.zoomOut, color: colors.textSecondary),
            ),
            Expanded(
              child: Slider(
                key: const Key('avatar-zoom-slider'),
                value: _zoom,
                min: 1,
                max: _maxScale,
                onChanged: _setZoom,
                activeColor: colors.accent,
              ),
            ),
            IconButton(
              key: const Key('avatar-zoom-in'),
              tooltip: 'Zoom in',
              onPressed: () => _setZoom(_zoom + 0.25),
              icon: Icon(AppIcons.zoomIn, color: colors.textSecondary),
            ),
          ],
        ),
        Text(
          'Drag to reposition',
          textAlign: TextAlign.center,
          style: AppType.caption.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }
}
