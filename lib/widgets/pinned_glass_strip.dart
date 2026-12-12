import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/palette.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import 'glass_surface.dart';

/// A control strip (filter pills, period tabs) that pins right under the
/// collapsed top bar and reads as part of it: one continuous surface.
///
/// Until the strip is pinned, nothing passes under it, so it is a plain
/// opaque background with no blur at all. Once the list has scrolled to
/// [pinnedOffset] it takes the collapsed bar's material through the same
/// [GlassSurface]: `TopBarTokens.materialBlur` and `materialAlpha` at rest,
/// the flat `glassPlainAlpha` fill while a list moves. The numbers are the
/// bar's own, never copied.
///
/// The child never changes parent when the state flips (the surface always
/// wraps it; only the blur and alphas change), so a horizontal pill row keeps
/// its scroll position. The widget rebuilds only when the pinned state flips,
/// not on every scroll pixel.
class PinnedGlassStrip extends StatefulWidget {
  const PinnedGlassStrip({
    super.key,
    required this.controller,
    required this.pinnedOffset,
    required this.child,
    this.fillKey,
    this.tuckedExtent = 0,
  });

  /// The scroll controller of the list the strip pins in.
  final ScrollController controller;

  /// Scroll offset at which the strip reaches the bottom of the collapsed
  /// bar and stays there.
  final double pinnedOffset;

  /// Key of the fill box, so tests can measure the strip's rectangle.
  final Key? fillKey;

  /// How much of the strip's top slides behind the collapsed bar once it is
  /// pinned (Insights' floating header tucks its period tabs there). The
  /// glass covers only the part below it, so every pixel gets exactly one
  /// tint and one blur: the bar's own over the tucked part, the strip's over
  /// the rest. Zero for a strip that stops at the bar's bottom edge.
  final double tuckedExtent;

  final Widget child;

  @override
  State<PinnedGlassStrip> createState() => _PinnedGlassStripState();
}

class _PinnedGlassStripState extends State<PinnedGlassStrip> {
  bool _pinned = false;
  bool _checkQueued = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_check);
    // A restored scroll offset is only known after the first layout.
    _queueCheck();
  }

  @override
  void didUpdateWidget(covariant PinnedGlassStrip old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_check);
      widget.controller.addListener(_check);
    }
    if (old.pinnedOffset != widget.pinnedOffset) _queueCheck();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_check);
    super.dispose();
  }

  void _queueCheck() {
    if (_checkQueued) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (mounted) _check();
    });
  }

  void _check() {
    final c = widget.controller;
    final pinned = c.hasClients && c.offset >= widget.pinnedOffset;
    if (pinned == _pinned) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // A scroll correction during layout: settle on the next frame.
      _queueCheck();
      return;
    }
    setState(() => _pinned = pinned);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // The child sits at the same slot in the Stack in both states; only the
    // layer under it changes, so its state (a pill row's scroll) survives.
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        if (_pinned)
          Positioned(
            top: widget.tuckedExtent,
            left: 0,
            right: 0,
            bottom: 0,
            child: GlassSurface(
              plain: plainTopBar,
              // Pinned on whole pixels: a hard clip keeps the edge from
              // anti-aliasing into a hairline under the bar.
              clipBehavior: Clip.hardEdge,
              blur: TopBarTokens.materialBlur,
              tint: colors.background,
              glassAlpha: TopBarTokens.materialAlpha,
              plainAlpha: DesignTokens.glassPlainAlpha,
              fill: (color) => ColoredBox(key: widget.fillKey, color: color),
              child: const SizedBox.expand(),
            ),
          )
        else
          Positioned.fill(
            child: ColoredBox(key: widget.fillKey, color: colors.background),
          ),
        widget.child,
      ],
    );
  }
}

/// Opacity of a control that slides under the collapsed bar, for a tuck
/// progress [t] of 0 (fully shown) to 1 (fully under). Shared by History's
/// search row and Insights' period tabs.
double tuckFadeOpacity(double t) => (1 - t * 1.6).clamp(0.0, 1.0);

/// The slight shrink that goes with [tuckFadeOpacity].
double tuckFadeScale(double t) => 1 - 0.06 * t;

/// Fades and shrinks [child] as the list scrolls it under the bar: progress
/// is `(offset - start) / extent` of [controller]. Once invisible it takes no
/// taps and has no semantics. Only this wrapper rebuilds per scroll pixel;
/// [child] and the wrappers around it never change, so nothing remounts.
class TuckFade extends StatelessWidget {
  const TuckFade({
    super.key,
    required this.controller,
    required this.start,
    required this.extent,
    required this.child,
    this.alignment = Alignment.center,
  });

  final ScrollController controller;
  final double start;
  final double extent;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      child: child,
      builder: (context, child) {
        final t = controller.hasClients
            ? ((controller.offset - start) / extent).clamp(0.0, 1.0)
            : 0.0;
        final hidden = tuckFadeOpacity(t) <= 0;
        return Opacity(
          opacity: tuckFadeOpacity(t),
          child: Transform.scale(
            scale: tuckFadeScale(t),
            alignment: alignment,
            child: IgnorePointer(
              ignoring: hidden,
              child: ExcludeSemantics(excluding: hidden, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Settles a control that is half under the collapsed bar: after a drag or
/// fling ends with the list strictly between [start] and `start + extent`,
/// it animates to the nearer end (jumps under reduced motion), like the
/// shared bar's own snap. History's search row and Insights' period tabs
/// share this.
///
/// Call [settle] from a `ScrollEndNotification`. The work is deferred a frame
/// (the end notification fires before the idle activity is installed) and
/// dropped if the user touched again. It never scrolls past the list's end:
/// on a list too short to reach `start + extent` the reachable end is used,
/// and a list already at an end is left alone, so it cannot loop.
class TuckSnap {
  TuckSnap({
    required this.state,
    required this.controller,
    required this.start,
    required this.extent,
  });

  final State state;
  final ScrollController controller;
  final double start;
  final double extent;
  bool _scheduled = false;

  /// The offset the list would settle to now, or null if it should not move.
  double? get _target {
    if (!controller.hasClients) return null;
    final offset = controller.offset;
    final end = math.min(start + extent, controller.position.maxScrollExtent);
    if (end <= start || offset <= start || offset >= end) return null;
    return offset - start >= (end - start) / 2 ? end : start;
  }

  void settle() {
    if (_scheduled || _target == null) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!state.mounted || !controller.hasClients) return;
      if (controller.position.isScrollingNotifier.value) return;
      final target = _target;
      if (target == null) return;
      final duration = Motion.of(state.context, TopBarTokens.snapDuration);
      if (duration == Duration.zero) {
        controller.jumpTo(target);
      } else {
        controller.animateTo(
          target,
          duration: duration,
          curve: TopBarTokens.snapCurve,
        );
      }
    });
  }
}
