import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../scroll_capture.dart' show kScrollCaptureBoundary;
import '../theme/palette.dart';
import '../theme/tokens.dart';

/// Shows [dialog] over the page, which rests as one picture meanwhile.
///
/// Behind an ordinary dialog the whole page is drawn again for every frame of
/// whatever moves in it, which takes longer than a frame on a budget phone.
/// Here the page is drawn once, as the dialog opens, and is not drawn at all
/// until it has gone.
///
/// The answer comes once the dialog has left, so what it changes on the page
/// does not run into its last frames.
Future<T?> showStillDialog<T>(
  BuildContext context, {
  required String barrierLabel,
  required Widget dialog,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final route = _StillDialogRoute<T>(
    picture: _pagePicture(context),
    size: MediaQuery.sizeOf(navigator.context),
    scrim: AppColors.of(context).shadow.withValues(alpha: 0.6),
    duration: Motion.of(context, Motion.fast),
    barrierLabel: barrierLabel,
    dialog: themes.wrap(dialog),
  );
  final result = await navigator.push(route);
  await route.completed;
  return result;
}

/// Null when it would not fit for long: the keyboard is about to close, or
/// nothing has been drawn yet. The dialog then opens over the live page.
ui.Image? _pagePicture(BuildContext context) {
  final view = View.of(context);
  final app = kScrollCaptureBoundary.currentContext?.findRenderObject();
  if (view.viewInsets.bottom > 0 || app is! RenderRepaintBoundary) return null;
  try {
    return app.toImageSync(pixelRatio: view.devicePixelRatio);
  } catch (_) {
    return null;
  }
}

class _StillDialogRoute<T> extends PopupRoute<T> {
  _StillDialogRoute({
    required ui.Image? picture,
    required this.size,
    required this.scrim,
    required this.duration,
    required this.barrierLabel,
    required this.dialog,
  }) : _picture = ValueNotifier(picture);

  final ValueNotifier<ui.Image?> _picture;

  /// The screen the picture was taken of.
  final Size size;
  final Color scrim;
  final Duration duration;
  final Widget dialog;

  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  /// The scrim lies over the picture, so the page draws it.
  @override
  Color? get barrierColor => null;

  @override
  Duration get transitionDuration => duration;

  /// Whether what is below is left out. Flutter asks only once a route has
  /// fully arrived; [_cover] says so for its way in and out as well.
  @override
  bool get opaque => _picture.value != null;

  void _cover() {
    if (overlayEntries.isNotEmpty) overlayEntries.first.opaque = opaque;
  }

  @override
  TickerFuture didPush() {
    final done = super.didPush();
    _cover();
    return done;
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    _cover();
    return popped;
  }

  /// The screen was turned: the picture is of no use, the live page comes back.
  void _drop() {
    final picture = _picture.value;
    if (picture == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isActive || _picture.value != picture) return;
      _picture.value = null;
      _cover();
      WidgetsBinding.instance.addPostFrameCallback((_) => picture.dispose());
    });
  }

  @override
  void dispose() {
    _picture.value?.dispose();
    _picture.dispose();
    super.dispose();
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    if (MediaQuery.sizeOf(context) != size) _drop();
    final eased = animation.drive(CurveTween(curve: Motion.ease));
    return Stack(
      fit: StackFit.expand,
      children: [
        // A tap beside the dialog goes through to the barrier, which closes it.
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PagePainter(
                _picture,
                MediaQuery.devicePixelRatioOf(context),
                scrim,
                eased,
              ),
            ),
          ),
        ),
        _Card(route: animation, shown: eased, child: dialog),
      ],
    );
  }
}

/// The page under its scrim, in one pass over the screen instead of two.
class _PagePainter extends CustomPainter {
  _PagePainter(this.picture, this.ratio, this.scrim, this.shown)
    : super(repaint: Listenable.merge([picture, shown]));

  final ValueNotifier<ui.Image?> picture;

  /// Its pixels to one of the screen's units.
  final double ratio;
  final Color scrim;
  final Animation<double> shown;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = scrim.withValues(alpha: scrim.a * shown.value);
    final image = picture.value;
    if (image == null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = dim);
      return;
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      // Pixel for pixel. Its size is rounded up, so fitting it to the screen
      // would squeeze it by one and roughen every edge.
      Rect.fromLTWH(0, 0, image.width / ratio, image.height / ratio),
      Paint()..colorFilter = ColorFilter.mode(dim, BlendMode.srcOver),
    );
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.picture != picture || old.scrim != scrim || old.shown != shown;
}

/// The dialog fades and grows as one picture: fading the real one would draw
/// it on a layer of its own for every frame. Once it has come, it is real.
class _Card extends StatefulWidget {
  const _Card({required this.route, required this.shown, required this.child});

  final Animation<double> route;
  final Animation<double> shown;
  final Widget child;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  late final SnapshotController _still = SnapshotController(
    allowSnapshotting: widget.route.isAnimating,
  );
  late final _CardPainter _painter = _CardPainter(widget.shown);

  @override
  void initState() {
    super.initState();
    widget.route.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) =>
      _still.allowSnapshotting = status.isAnimating;

  @override
  void dispose() {
    widget.route.removeStatusListener(_onStatus);
    _painter.dispose();
    _still.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _still,
    painter: _painter,
    child: widget.child,
  );
}

class _CardPainter extends SnapshotPainter {
  _CardPainter(this.shown) {
    shown.addListener(notifyListeners);
  }

  final Animation<double> shown;

  @override
  void paint(
    PaintingContext context,
    ui.Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final t = shown.value.clamp(0.0, 1.0);
    final box = Rect.fromCenter(
      center: offset + size.center(Offset.zero),
      width: size.width * (0.96 + 0.04 * t),
      height: size.height * (0.96 + 0.04 * t),
    );
    context.canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      box,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, t),
    );
  }

  @override
  void dispose() {
    shown.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  bool shouldRepaint(_CardPainter old) => old.shown != shown;
}
