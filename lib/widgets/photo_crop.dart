import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';

/// How a photo sits in its square: the zoom, and where the zoomed square
/// starts.
typedef PhotoFraming = ({double scale, double dx, double dy});

const PhotoFraming kUnframed = (scale: 1, dx: 0, dy: 0);

/// The photo as [framing] places it, in a square of [size]. The rest of the
/// photo stays outside the square, for the shape around it to clip.
class PhotoFrame extends StatelessWidget {
  const PhotoFrame({
    super.key,
    required this.image,
    required this.framing,
    required this.size,
    this.fit = BoxFit.cover,
  });

  final ImageProvider image;
  final ValueListenable<PhotoFraming> framing;
  final double size;
  final BoxFit fit;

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
        fit: fit,
        child: Image(
          image: image,
          errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
        ),
      ),
    ),
  );
}

/// The crop shared by the profile photo and the QR cards: drag to move the
/// photo, pinch or use the slider to zoom. [frame] draws the shape around the
/// square. With [BoxFit.cover] the photo always fills the square; with
/// [BoxFit.contain] all of it shows until it is zoomed.
class PhotoCrop extends StatefulWidget {
  const PhotoCrop({
    super.key,
    required this.image,
    required this.framing,
    required this.size,
    required this.keyPrefix,
    required this.frame,
    this.fit = BoxFit.cover,
    this.maxScale = 4,
    this.hint = 'Drag to reposition',
  });

  final ImageProvider image;

  /// Read and changed here; a preview elsewhere can follow it.
  final ValueNotifier<PhotoFraming> framing;
  final double size;

  /// Of the test keys: "avatar" gives `avatar-photo-crop`, `avatar-zoom-in`.
  final String keyPrefix;
  final Widget Function(BuildContext context, Widget crop) frame;
  final BoxFit fit;
  final double maxScale;
  final String hint;

  @override
  State<PhotoCrop> createState() => _PhotoCropState();
}

class _PhotoCropState extends State<PhotoCrop> {
  /// How far the photo reaches past the square on each side, before zoom.
  /// Below zero when it stops short of it.
  Offset _spare = Offset.zero;
  double _startScale = 1;

  ImageStream? _stream;
  late final _listener = ImageStreamListener(_onImage, onError: (_, _) {});

  double get _size => widget.size;
  PhotoFraming get _framing => widget.framing.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measure();
  }

  @override
  void didUpdateWidget(covariant PhotoCrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) {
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
    final next = widget.image.resolve(createLocalImageConfiguration(context));
    if (next.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool _) {
    final w = info.image.width.toDouble();
    final h = info.image.height.toDouble();
    info.dispose();
    final side = widget.fit == BoxFit.contain ? math.max(w, h) : math.min(w, h);
    _spare = Offset(w / side - 1, h / side - 1) * (_size / 2);
    // A framing saved by an older version may leave a gap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _place(_framing.scale, Offset(_framing.dx, _framing.dy));
    });
  }

  /// Moves the photo there, or as near as it still fills the square. A side
  /// too short to fill it stays centred.
  void _place(double scale, Offset at) {
    double within(double value, double spare) {
      final least = _size - scale * (_size + spare);
      final most = scale * spare;
      return least > most ? (least + most) / 2 : value.clamp(least, most);
    }

    widget.framing.value = (
      scale: scale,
      dx: within(at.dx, _spare.dx),
      dy: within(at.dy, _spare.dy),
    );
  }

  /// Zooms around [focus], the point that stays where it is (the middle when
  /// null), and then moves the photo by [move].
  void _zoomTo(double value, {Offset? focus, Offset move = Offset.zero}) {
    final middle = focus ?? Offset(_size / 2, _size / 2);
    final next = value.clamp(1.0, widget.maxScale);
    final from = Offset(_framing.dx, _framing.dy);
    final still = middle - (middle - from) * (next / _framing.scale);
    _place(next, still + move);
  }

  Widget _crop() => RawGestureDetector(
    key: Key('${widget.keyPrefix}-photo-crop'),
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
    child: PhotoFrame(
      image: widget.image,
      framing: widget.framing,
      size: _size,
      fit: widget.fit,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        widget.frame(context, _crop()),
        const SizedBox(height: AppSpacing.headingToCard),
        Row(
          children: [
            IconButton(
              key: Key('${widget.keyPrefix}-zoom-out'),
              tooltip: 'Zoom out',
              onPressed: () => _zoomTo(_framing.scale - 0.25),
              icon: Icon(AppIcons.zoomOut, color: colors.textSecondary),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: widget.framing,
                builder: (context, f, _) => Slider(
                  key: Key('${widget.keyPrefix}-zoom-slider'),
                  value: f.scale.clamp(1.0, widget.maxScale),
                  min: 1,
                  max: widget.maxScale,
                  onChanged: _zoomTo,
                  activeColor: colors.accent,
                ),
              ),
            ),
            IconButton(
              key: Key('${widget.keyPrefix}-zoom-in'),
              tooltip: 'Zoom in',
              onPressed: () => _zoomTo(_framing.scale + 0.25),
              icon: Icon(AppIcons.zoomIn, color: colors.textSecondary),
            ),
          ],
        ),
        Text(
          widget.hint,
          textAlign: TextAlign.center,
          style: AppType.caption.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }
}

/// Takes the touch at once. Otherwise the sheet or page around it, which also
/// listens for a drag up or down, would move instead of the photo.
class _PhotoGesture extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// The part of a [width] x [height] photo that shows in a [size] square, in
/// whole pixels, for a photo shown with [BoxFit.contain].
@visibleForTesting
ui.Rect containCropRect(
  int width,
  int height,
  PhotoFraming framing,
  double size,
) {
  // Photo pixels in one dp of the square.
  final px = math.max(width, height) / size / framing.scale;
  double start(double d, int side) =>
      side / 2 - (size / 2 * framing.scale + d) * px;
  final x = start(framing.dx, width);
  final y = start(framing.dy, height);
  final left = x.round().clamp(0, width - 1);
  final top = y.round().clamp(0, height - 1);
  return ui.Rect.fromLTRB(
    left.toDouble(),
    top.toDouble(),
    (x + size * px).round().clamp(left + 1, width).toDouble(),
    (y + size * px).round().clamp(top + 1, height).toDouble(),
  );
}

/// What [framing] shows of a photo, cut from its own pixels as a PNG. Nothing
/// is resized, so a QR code stays as sharp as it was.
Future<Uint8List> cropContained(
  Uint8List bytes,
  PhotoFraming framing,
  double size,
) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final photo = (await codec.getNextFrame()).image;
  codec.dispose();
  final from = containCropRect(photo.width, photo.height, framing, size);
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    photo,
    from,
    Offset.zero & from.size,
    Paint()..filterQuality = FilterQuality.none,
  );
  final picture = recorder.endRecording();
  final cut = await picture.toImage(from.width.toInt(), from.height.toInt());
  final png = await cut.toByteData(format: ui.ImageByteFormat.png);
  for (final d in [photo.dispose, picture.dispose, cut.dispose]) {
    d();
  }
  return png!.buffer.asUint8List();
}
