import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';

/// Swipe a list row left to reveal a narrow Delete panel. The one widget for
/// History and Home's Recent list; screens style nothing.
///
/// Feel (numbers in `design/tokens.json` -> `swipe`):
/// * The sideways drag is claimed only after [DesignTokens.swipeClaimDistance]
///   of horizontal travel that is at least [DesignTokens.swipeClaimRatio] times
///   the vertical travel. A slanted stroke reaches the vertical touch slop
///   first, so the list scrolls and the row never moves.
/// * Once claimed the row starts from rest and follows the finger at
///   [DesignTokens.swipeFollowFactor]; past the panel it rubber-bands at
///   [DesignTokens.swipeRubberFactor] of that.
/// * Release opens past [DesignTokens.swipeOpenFraction] of the panel, or on a
///   fast left flick that is past [DesignTokens.swipeFlickOpenMinFraction];
///   a rightward flick always closes.
///
/// The row slides over a stationary panel (like a drawer behind it), so at
/// rest nothing extra is built: one `Stack` slot and the row itself, no layer.
/// While dragging, only a transform and the panel rebuild, never the row.
class SwipeToDelete extends StatefulWidget {
  const SwipeToDelete({
    super.key,
    required this.child,
    required this.onDelete,
    this.enabled = true,
  });

  /// Off (History while selecting): no swipe, no Delete action.
  final bool enabled;

  final Widget child;
  final VoidCallback onDelete;

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete>
    with SingleTickerProviderStateMixin {
  static const double _panel = DesignTokens.swipePanelWidth;

  /// How far the row is pulled open, in dp (0 = closed, [_panel] = open;
  /// more only while rubber-banding).
  final ValueNotifier<double> _open = ValueNotifier(0);
  late final AnimationController _settle = AnimationController(vsync: this)
    ..addListener(() => _open.value = _from + (_to - _from) * _curve.value);
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _settle,
    curve: Motion.ease,
  );
  double _from = 0;
  double _to = 0;
  double _base = 0;
  double _finger = 0;
  ScrollPosition? _position;

  bool get _isOpen => _open.value > 0.5;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.isScrollingNotifier.removeListener(_onScrolling);
      _position = position;
      position?.isScrollingNotifier.addListener(_onScrolling);
    }
  }

  @override
  void didUpdateWidget(SwipeToDelete old) {
    super.didUpdateWidget(old);
    if (old.enabled && !widget.enabled && _open.value > 0) _animateTo(0);
  }

  @override
  void dispose() {
    _position?.isScrollingNotifier.removeListener(_onScrolling);
    _curve.dispose();
    _settle.dispose();
    _open.dispose();
    super.dispose();
  }

  /// An open row closes when the list starts to scroll.
  void _onScrolling() {
    if (_position?.isScrollingNotifier.value == true && _open.value > 0) {
      _animateTo(0);
    }
  }

  void _animateTo(double target) {
    _from = _open.value;
    _to = target;
    final duration = Motion.of(context, Motion.fast);
    if (duration == Duration.zero || _from == _to) {
      _settle.stop();
      _open.value = target;
      return;
    }
    _settle.duration = duration;
    _settle.forward(from: 0);
  }

  double _claimDistance() =>
      _isOpen ? kTouchSlop : DesignTokens.swipeClaimDistance;

  void _onStart(DragStartDetails details) {
    _settle.stop();
    _base = _open.value;
    _finger = 0;
  }

  void _onUpdate(DragUpdateDetails details) {
    _finger += details.delta.dx;
    // Leftward finger travel opens. Reduced by the follow factor, then
    // rubber-banded past the panel.
    var pos = _base - _finger * DesignTokens.swipeFollowFactor;
    if (pos > _panel) {
      pos = _panel + (pos - _panel) * DesignTokens.swipeRubberFactor;
    }
    _open.value = math.max(0, pos);
  }

  void _onEnd(DragEndDetails details) {
    final left = -(details.primaryVelocity ?? 0); // dp/s, leftward positive
    final fraction = math.min(_open.value, _panel) / _panel;
    final bool open;
    if (left < -DesignTokens.swipeFlickCloseVelocity) {
      open = false;
    } else if (left > DesignTokens.swipeFlickOpenVelocity &&
        fraction > DesignTokens.swipeFlickOpenMinFraction) {
      open = true;
    } else {
      open = fraction > DesignTokens.swipeOpenFraction;
    }
    _animateTo(open ? _panel : 0);
  }

  void _onCancel() => _animateTo(_open.value > _panel / 2 ? _panel : 0);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      customSemanticsActions: widget.enabled
          ? {const CustomSemanticsAction(label: 'Delete'): widget.onDelete}
          : null,
      child: RawGestureDetector(
        gestures: {
          if (widget.enabled)
          _SwipeRecognizer:
              GestureRecognizerFactoryWithHandlers<_SwipeRecognizer>(
                () => _SwipeRecognizer(),
                (r) {
                  r
                    ..claimDistance = _claimDistance
                    ..onStart = _onStart
                    ..onUpdate = _onUpdate
                    ..onEnd = _onEnd
                    ..onCancel = _onCancel;
                },
              ),
        },
        child: ValueListenableBuilder<double>(
          valueListenable: _open,
          child: widget.child,
          builder: (context, open, row) {
            return Stack(
              fit: StackFit.passthrough,
              children: [
                // Slot 0: the panel, only while the row is pulled open.
                open > 0
                    ? Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        width: open,
                        child: _DeletePanel(
                          colors: colors,
                          onDelete: widget.onDelete,
                        ),
                      )
                    : const SizedBox.shrink(),
                // The row never changes parent, so its state survives.
                Transform.translate(offset: Offset(-open, 0), child: row),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Fixed-width Delete panel, revealed from the right as the row slides off it.
class _DeletePanel extends StatelessWidget {
  const _DeletePanel({required this.colors, required this.onDelete});

  final AppColors colors;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: colors.expense,
      child: ClipRect(
        // The icon box keeps its full width while the panel is only partly
        // uncovered, so it is revealed, not squeezed.
        child: OverflowBox(
          alignment: Alignment.centerRight,
          minWidth: DesignTokens.swipePanelWidth,
          maxWidth: DesignTokens.swipePanelWidth,
          child: SizedBox(
            width: DesignTokens.swipePanelWidth,
            child: Tooltip(
              message: 'Delete',
              child: Semantics(
                button: true,
                label: 'Delete',
                excludeSemantics: true,
                child: InkResponse(
                  onTap: onDelete,
                  child: Center(
                    child: Icon(
                      AppIcons.delete,
                      size: 24,
                      color: colors.onAccent,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontal drag that is accepted only for a clear sideways stroke:
/// horizontal travel over [claimDistance] and at least
/// [DesignTokens.swipeClaimRatio] times the vertical travel. Everything else
/// is left to the list's vertical scroll.
class _SwipeRecognizer extends HorizontalDragGestureRecognizer {
  late double Function() claimDistance;
  Offset? _origin;
  Offset _moved = Offset.zero;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _origin = event.position;
    _moved = Offset.zero;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && _origin != null) {
      _moved = event.position - _origin!;
    }
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final dx = _moved.dx.abs();
    return dx > claimDistance() &&
        dx >= DesignTokens.swipeClaimRatio * _moved.dy.abs();
  }
}
