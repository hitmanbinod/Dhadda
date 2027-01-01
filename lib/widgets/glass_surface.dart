import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import 'scroll_activity.dart';

/// The frosted material of the floating nav capsule and the notice card, the
/// only glass left in the app (the top bar and the pinned strips are solid
/// background).
///
/// At rest it is a blurred, translucent fill. While a list under the nearest
/// [ScrollActivityScope] is moving, the blur is dropped and the same tint is
/// drawn flatter and more opaque ([plainAlpha]): the blur is the costliest
/// thing on screen during a fling. The swap to flat is instant; the glass
/// comes back with a short fade (`motion.glassRestore`, zero under reduced
/// motion) once scrolling has stopped. Outside a scope it never swaps for a
/// scroll.
///
/// It is also flat while another route covers this one (a sheet, dialog, menu
/// or pushed page), and turns back to glass once that route has left. Every
/// frame of the covering animation would otherwise blur the bar again.
///
/// [hold] keeps it flat for a reason of the caller's own, such as a card that
/// is still moving.
///
/// The first one in the process, the app's own bar at launch, starts flat too:
/// the blur made the first picture slower to draw. It turns to glass once
/// Home's entrance is over.
///
/// Layers, bottom to top, inside one clip:
/// 1. the backdrop blur, an empty box that exists only while blurring;
/// 2. the tinted fill from [fill];
/// 3. [child], which never moves in the tree, so its state survives swaps.
/// The blur is a sibling of the content, not its ancestor, for that reason;
/// no `RepaintBoundary` or `saveLayer` is added beyond the blur's own.
class GlassSurface extends StatefulWidget {
  const GlassSurface({
    super.key,
    required this.blur,
    required this.tint,
    required this.glassAlpha,
    required this.plainAlpha,
    required this.fill,
    required this.child,
    this.radius,
    this.clipBehavior = Clip.antiAlias,
    this.hold,
  });

  /// Blur sigma at rest. Zero or less draws no blur at all.
  final double blur;

  /// Fill colour; its own alpha is ignored.
  final Color tint;

  /// Fill opacity over the blur, and the (higher) opacity of the flat fill.
  final double glassAlpha;
  final double plainAlpha;

  /// Paints the fill in the given colour (a [ColoredBox] or a decorated box).
  final Widget Function(Color color) fill;

  /// Clip corners; null clips to the rectangle.
  final BorderRadius? radius;
  final Clip clipBehavior;

  /// Flat while true; the glass fades in once it turns false. Listened to, so
  /// that a change redraws the glass alone and never rebuilds [child].
  final ValueListenable<bool>? hold;
  final Widget child;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface>
    with SingleTickerProviderStateMixin {
  static bool _launched = false;

  /// 0 = glass, 1 = flat.
  late final AnimationController _flat = AnimationController(vsync: this);
  ScrollMotion? _activity;
  bool _covered = false;
  Duration _restore = Duration.zero;

  /// How long a leaving route gets before the glass comes back.
  Duration _uncover = Duration.zero;

  bool get _busy =>
      widget.hold?.value == true ||
      _covered ||
      _activity?.moving.value == true;

  @override
  void initState() {
    super.initState();
    widget.hold?.addListener(_onMoving);
  }

  @override
  void didUpdateWidget(GlassSurface old) {
    super.didUpdateWidget(old);
    if (old.hold == widget.hold) return;
    old.hold?.removeListener(_onMoving);
    widget.hold?.addListener(_onMoving);
    _onMoving();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restore = Motion.of(
      context,
      Duration(milliseconds: DesignTokens.motionGlassRestore.round()),
    );
    _uncover = Motion.of(context, Motion.slow);
    final activity = ScrollActivityScope.maybeOf(context);
    if (activity != _activity) {
      _activity?.moving.removeListener(_onMoving);
      _activity = activity;
      activity?.moving.addListener(_onMoving);
      _flat.value = _busy ? 1 : 0;
    } else if (widget.hold?.value == true) {
      _flat.value = 1;
    }
    if (!_launched) {
      _launched = true;
      if (_restore > Duration.zero) {
        const wait = Duration(milliseconds: 600);
        _flat.value = 1;
        if (!_busy) _settleAfter(wait);
      }
    }
    final covered = ModalRoute.isCurrentOf(context) == false;
    if (covered != _covered) {
      _covered = covered;
      if (_busy) {
        _flat.value = 1;
      } else {
        _settleAfter(_uncover);
      }
    }
  }

  /// Back to glass, once [wait] has passed.
  void _settleAfter(Duration wait) {
    final total = wait + _restore;
    _flat.animateTo(
      0,
      duration: total,
      curve: total == Duration.zero
          ? Curves.linear
          : Interval(wait.inMicroseconds / total.inMicroseconds, 1),
    );
  }

  void _onMoving() {
    if (_busy) {
      // Setting the value also stops a fade that is still running.
      _flat.value = 1;
    } else {
      _flat.animateTo(0, duration: _restore);
    }
  }

  @override
  void dispose() {
    widget.hold?.removeListener(_onMoving);
    _activity?.moving.removeListener(_onMoving);
    _flat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final surface = AnimatedBuilder(
      animation: _flat,
      child: w.child,
      builder: (context, child) {
        final flat = _flat.value;
        final alpha = lerpDouble(
          w.glassAlpha,
          w.plainAlpha > w.glassAlpha ? w.plainAlpha : w.glassAlpha,
          flat,
        )!;
        // An opaque flat fill hides the blur as it starts, so it needs no ramp:
        // one strength is cheaper than a new one on every frame.
        final sigma = w.plainAlpha < 1
            ? w.blur * (1 - flat)
            : flat < 1
            ? w.blur
            : 0.0;
        return Stack(
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: sigma > 0.01
                  ? BackdropFilter.grouped(
                      filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                      child: const SizedBox.expand(),
                    )
                  : const SizedBox.shrink(),
            ),
            Positioned.fill(child: w.fill(w.tint.withValues(alpha: alpha))),
            child!,
          ],
        );
      },
    );
    return w.radius == null
        ? ClipRect(clipBehavior: w.clipBehavior, child: surface)
        : ClipRRect(
            borderRadius: w.radius!,
            clipBehavior: w.clipBehavior,
            child: surface,
          );
  }
}
