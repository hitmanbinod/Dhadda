import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import 'scroll_activity.dart';

/// PREVIEW SWITCH, not a feature: `--dart-define=PLAIN_TOP_BAR=true` makes the
/// collapsing top bar and the pinned filter strip a solid `colors.background`
/// at all times (no blur, no alpha). The nav capsule never reads it.
const bool kPlainTopBar = bool.fromEnvironment('PLAIN_TOP_BAR');

/// Test-only override that forces the plain mode without a compile define.
@visibleForTesting
bool debugForcePlainTopBar = false;

/// Whether the top bar and the pinned strip draw solid, not glass.
bool get plainTopBar => kPlainTopBar || debugForcePlainTopBar;

/// The one frosted material for the floating nav capsule and the collapsing
/// top bar.
///
/// At rest it is a blurred, translucent fill. While a list under the nearest
/// [ScrollActivityScope] is moving, the blur is dropped and the same tint is
/// drawn flatter and more opaque ([plainAlpha]): the blur is the costliest
/// thing on screen during a fling. The swap to flat is instant; the glass
/// comes back with a short fade (`motion.glassRestore`, zero under reduced
/// motion) once scrolling has stopped. Outside a scope it is always glass.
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
    this.plain = false,
  });

  /// Preview switch: a solid, fully opaque fill with no blur, always.
  final bool plain;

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
  final Widget child;

  @override
  State<GlassSurface> createState() => _GlassSurfaceState();
}

class _GlassSurfaceState extends State<GlassSurface>
    with SingleTickerProviderStateMixin {
  /// 0 = glass, 1 = flat.
  late final AnimationController _flat = AnimationController(vsync: this);
  ScrollMotion? _activity;
  Duration _restore = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _restore = Motion.of(
      context,
      Duration(milliseconds: DesignTokens.motionGlassRestore.round()),
    );
    final activity = ScrollActivityScope.maybeOf(context);
    if (activity != _activity) {
      _activity?.moving.removeListener(_onMoving);
      _activity = activity;
      activity?.moving.addListener(_onMoving);
      _flat.value = activity?.moving.value == true ? 1 : 0;
    }
  }

  void _onMoving() {
    if (_activity!.moving.value) {
      // Setting the value also stops a fade that is still running.
      _flat.value = 1;
    } else {
      _flat.animateTo(0, duration: _restore);
    }
  }

  @override
  void dispose() {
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
        final alpha = w.plain
            ? 1.0
            : lerpDouble(
                w.glassAlpha,
                w.plainAlpha > w.glassAlpha ? w.plainAlpha : w.glassAlpha,
                flat,
              )!;
        final sigma = w.plain ? 0.0 : w.blur * (1 - flat);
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
