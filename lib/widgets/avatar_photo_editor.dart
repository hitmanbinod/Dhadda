import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'avatar_photo_stub.dart'
    if (dart.library.io) 'avatar_photo_io.dart';

/// How the photo sits in the circle: its zoom, and where the zoomed 180dp
/// square starts.
typedef AvatarFraming = ({double scale, double dx, double dy});

const AvatarFraming kAvatarUnframed = (scale: 1, dx: 0, dy: 0);

/// The photo as [framing] places it, in a square of [size]. The rest of the
/// photo stays outside the square, for the circle around it to clip.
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
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: framing,
    builder: (context, f, photo) => Transform(
      transform: Matrix4.diagonal3Values(f.scale, f.scale, 1)
        ..setTranslationRaw(f.dx, f.dy, 0),
      child: photo,
    ),
    child: SizedBox.square(
      dimension: size,
      child: FittedBox(
        fit: BoxFit.cover,
        child: Image(
          image: avatarPhotoProvider(path),
          errorBuilder: (_, _, _) => const SizedBox.square(dimension: size),
        ),
      ),
    ),
  );
}

/// Photo tab editor. A 180dp circular crop with the accent ring: drag to move
/// the photo, pinch or use the slider to zoom (1x-4x). The photo always fills
/// the circle. The visible circle is rendered to a 512x512 PNG by [exportPng].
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
  static const double _maxScale = 4;

  final _boundary = GlobalKey();

  /// How far the photo reaches past the square on each side, before zoom.
  Offset _spare = Offset.zero;
  double _startScale = 1;

  ImageStream? _stream;
  late final _listener = ImageStreamListener(_onImage, onError: (_, _) {});

  AvatarFraming get _framing => widget.framing.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measure();
  }

  @override
  void didUpdateWidget(covariant AvatarPhotoEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _spare = Offset.zero;
      _measure();
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  void _measure() {
    final next = avatarPhotoProvider(
      widget.path,
    ).resolve(createLocalImageConfiguration(context));
    if (next.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool _) {
    final w = info.image.width.toDouble();
    final h = info.image.height.toDouble();
    info.dispose();
    final short = math.min(w, h);
    _spare = Offset(w / short - 1, h / short - 1) * (_size / 2);
    // A framing saved by an older version may leave a gap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _place(_framing.scale, Offset(_framing.dx, _framing.dy));
    });
  }

  /// Moves the photo there, or as near as it still fills the circle.
  void _place(double scale, Offset at) {
    double within(double value, double spare) => value.clamp(
      _size - scale * (_size + spare),
      scale * spare,
    );
    widget.framing.value = (
      scale: scale,
      dx: within(at.dx, _spare.dx),
      dy: within(at.dy, _spare.dy),
    );
  }

  /// Zooms around [focus], the point that stays where it is, and then moves
  /// the photo by [move].
  void _zoomTo(
    double value, {
    Offset focus = const Offset(_size / 2, _size / 2),
    Offset move = Offset.zero,
  }) {
    final next = value.clamp(1.0, _maxScale);
    final from = Offset(_framing.dx, _framing.dy);
    final still = focus - (focus - from) * (next / _framing.scale);
    _place(next, still + move);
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

  Widget _photo() => RawGestureDetector(
    key: const Key('avatar-photo-crop'),
    behavior: HitTestBehavior.opaque,
    gestures: {
      _PhotoGesture: GestureRecognizerFactoryWithHandlers<_PhotoGesture>(
        _PhotoGesture.new,
        (gesture) => gesture
          ..onStart = ((_) => _startScale = _framing.scale)
          ..onUpdate = ((d) => _zoomTo(
            _startScale * d.scale,
            focus: d.localFocalPoint - d.focalPointDelta,
            move: d.focalPointDelta,
          )),
      ),
    },
    child: RepaintBoundary(
      key: _boundary,
      child: ClipOval(
        child: AvatarPhotoFrame(path: widget.path, framing: widget.framing),
      ),
    ),
  );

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
              Container(
                width: _size + 8,
                height: _size + 8,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.accent, width: 2),
                ),
                child: SizedBox.square(
                  dimension: _size,
                  child: _photo(),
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
              onPressed: () => _zoomTo(_framing.scale - 0.25),
              icon: Icon(AppIcons.zoomOut, color: colors.textSecondary),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: widget.framing,
                builder: (context, f, _) => Slider(
                  key: const Key('avatar-zoom-slider'),
                  value: f.scale.clamp(1.0, _maxScale),
                  min: 1,
                  max: _maxScale,
                  onChanged: _zoomTo,
                  activeColor: colors.accent,
                ),
              ),
            ),
            IconButton(
              key: const Key('avatar-zoom-in'),
              tooltip: 'Zoom in',
              onPressed: () => _zoomTo(_framing.scale + 0.25),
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

/// Takes the touch at once. Otherwise the sheet, which also listens for a drag
/// up or down, would scroll or close instead of the photo moving.
class _PhotoGesture extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}
