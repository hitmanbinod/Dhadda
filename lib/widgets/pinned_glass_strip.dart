import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/palette.dart';
import '../theme/top_bar_tokens.dart';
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
  });

  /// The scroll controller of the list the strip pins in.
  final ScrollController controller;

  /// Scroll offset at which the strip reaches the bottom of the collapsed
  /// bar and stays there.
  final double pinnedOffset;

  /// Key of the fill box, so tests can measure the strip's rectangle.
  final Key? fillKey;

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
    return GlassSurface(
      // The rectangle is pinned to the bar's bottom edge on whole pixels; a
      // hard clip keeps its edge from anti-aliasing into a hairline.
      clipBehavior: Clip.hardEdge,
      blur: _pinned ? TopBarTokens.materialBlur : 0,
      tint: colors.background,
      glassAlpha: _pinned ? TopBarTokens.materialAlpha : 1,
      plainAlpha: _pinned ? DesignTokens.glassPlainAlpha : 1,
      fill: (color) => ColoredBox(key: widget.fillKey, color: color),
      child: widget.child,
    );
  }
}
