import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import 'glance_card.dart';
import 'scroll_activity.dart';
import 'section_header.dart';

/// One card of a [CardStack].
typedef StackedCard = ({String id, String title, GlanceData data});

/// Home's small cards in one place: the front card whole, the edges of the
/// ones behind it under it. A sideways swipe or a tap on the dots brings the
/// next one; it goes round and never moves by itself. The section title and
/// the dots name the card in front.
///
/// Built to cost nothing: at rest only the front card exists. While moving
/// there are two, each in its own layer that only slides; the edges, the card
/// coming up and the veil over it are plain shapes in one painter each. No
/// blur, shadow or opacity layer, and no widget rebuilds from frame to frame.
class CardStack extends StatefulWidget {
  const CardStack({super.key, required this.cards})
    : assert(cards.length > 1, 'one card needs no stack');

  final List<StackedCard> cards;

  /// How far each card behind stands out below the one before it.
  static const double _step = DesignTokens.cardStackStep;

  @override
  State<CardStack> createState() => _CardStackState();
}

class _CardStackState extends State<CardStack>
    with SingleTickerProviderStateMixin {
  /// How far the cards have moved: 0 at rest, 1 when the next card is in
  /// front, -1 when the one before it is.
  late final AnimationController _move = AnimationController.unbounded(
    vsync: this,
  )..addListener(_onMove);

  /// The front card at rest, by id: it stays in front when others come or go.
  late String _frontId = widget.cards.first.id;
  final Map<String, GlobalKey> _keys = {};

  /// -1, 0 or 1: the side the cards are moving to. The tree changes only here.
  int _side = 0;
  late final ValueNotifier<int> _named = ValueNotifier(_front);
  double _width = 1;

  int get _count => widget.cards.length;
  int get _front {
    final i = widget.cards.indexWhere((c) => c.id == _frontId);
    return i < 0 ? 0 : i;
  }

  int _at(int index) => index % _count;

  @override
  void didUpdateWidget(CardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.cards.any((c) => c.id == _frontId)) {
      _frontId = widget.cards.first.id;
      _move.stop();
      _side = 0;
      // Not through the listener: this is already a build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_move.isAnimating) _move.value = 0;
      });
    }
    _named.value = _at(_front + _move.value.round());
  }

  @override
  void dispose() {
    _move.dispose();
    _named.dispose();
    super.dispose();
  }

  void _onMove() {
    final side = _move.value.sign.toInt();
    if (side != _side) setState(() => _side = side);
    _named.value = _at(_front + _move.value.round());
  }

  void _drag(DragUpdateDetails details) {
    final next = _move.value - (details.primaryDelta ?? 0) / _width;
    _move.value = next.clamp(-1.0, 1.0);
  }

  void _release(double velocity) {
    final moved = _move.value;
    if (moved == 0) return;
    final way = moved.sign;
    final flung =
        velocity.abs() > DesignTokens.cardStackFling && -velocity.sign == way;
    final kept =
        velocity.abs() <= DesignTokens.cardStackFling &&
        moved.abs() > DesignTokens.cardStackCommit;
    _settle(flung || kept ? way : 0);
  }

  Future<void> _settle(double to) async {
    if (to != 0) Haptics.selection();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _move.value = to;
    } else {
      final duration = Duration(
        milliseconds: DesignTokens.motionCardStackSettle.round(),
      );
      ScrollActivityScope.maybeOf(context)?.hold(duration);
      try {
        await _move
            .animateTo(to, duration: duration, curve: Curves.easeOutCubic)
            .orCancel;
      } on TickerCanceled {
        return; // caught by a finger, or by a new tap
      }
    }
    if (!mounted || to == 0) return;
    _frontId = widget.cards[_at(_front + to.toInt())].id;
    _move.value = 0;
  }

  void _step(int way) {
    if (_move.isAnimating || _side != 0) return;
    _settle(way.toDouble());
  }

  Widget _keyed(StackedCard card, {required bool front}) => _Slot(
    key: _keys.putIfAbsent(card.id, GlobalKey.new),
    data: card.data,
    front: front,
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final metrics = GlanceMetrics.of(context);
    final height = metrics.card;
    // The card that is on its way out to the left, or back in from there.
    final top = _at(_side < 0 ? _front - 1 : _front);
    final under = _at(top + 1);
    final behind = _count > 2 ? 2 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: _named,
          builder: (context, named, _) => SectionHeader(
            widget.cards[_at(named)].title,
            minHeight: Sizes.minTap,
            trailing: _Dots(
              count: _count,
              active: _at(named),
              label: widget.cards[_at(named)].title,
              onNext: () => _step(1),
              onPrevious: () => _step(-1),
            ),
          ),
        ),
        SizedBox(
          height:
              AppSpacing.headingToCard - SectionHeader.extraEach(Sizes.minTap),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            _width = constraints.maxWidth + DesignTokens.cardStackGap;
            return GestureDetector(
              key: const Key('home-card-stack'),
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) {
                _move.stop();
                // The bar's glass stays flat while cards move under it.
                ScrollActivityScope.maybeOf(context)
                    ?.hold(const Duration(milliseconds: 600));
              },
              onHorizontalDragUpdate: _drag,
              onHorizontalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
              onHorizontalDragCancel: () => _release(0),
              child: SizedBox(
                height: height + behind * CardStack._step,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _DeckPainter(
                            move: _move,
                            behind: behind,
                            height: height,
                            card: colors.card,
                            far: Color.lerp(
                              colors.card,
                              colors.background,
                              0.5,
                            )!,
                            line: colors.cardBorder,
                            edge: colors.textPrimary.withValues(alpha: 0.13),
                          ),
                        ),
                      ),
                    ),
                    if (_side != 0)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: height,
                        child: ExcludeSemantics(
                          child: IgnorePointer(
                            child: _Slide(
                              move: _move,
                              offset: (t) =>
                                  Offset(0, (1 - t) * CardStack._step),
                              child: CustomPaint(
                                foregroundPainter: _VeilPainter(
                                  move: _move,
                                  color: colors.card,
                                ),
                                child: _keyed(
                                  widget.cards[under],
                                  front: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: height,
                      child: _Slide(
                        move: _move,
                        offset: (t) => Offset(-t * _width, 0),
                        child: _keyed(widget.cards[top], front: true),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// How far the top card is on its way out, 0..1, whichever way it moves.
double _gone(double move) => move < 0 ? 1 + move : move;

/// Moves [child]'s layer; nothing under it is rebuilt or repainted.
class _Slide extends StatelessWidget {
  const _Slide({required this.move, required this.offset, required this.child});

  final Animation<double> move;
  final Offset Function(double gone) offset;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: move,
    child: RepaintBoundary(child: child),
    builder: (context, child) =>
        Transform.translate(offset: offset(_gone(move.value)), child: child),
  );
}

/// A card that keeps its state when it comes to the front. Behind, it is only
/// what is on the card: [_DeckPainter] draws the card itself, growing.
class _Slot extends StatelessWidget {
  const _Slot({super.key, required this.data, required this.front});

  final GlanceData data;
  final bool front;

  @override
  Widget build(BuildContext context) => front
      ? GlanceCard(data: data)
      : Padding(
          // The card's border and padding.
          padding: const EdgeInsets.all(Spacing.lg + 1),
          child: GlanceBody(data: data),
        );
}

/// The cards behind the front one, as plain shapes. The nearest grows into a
/// full card while the front one leaves.
class _DeckPainter extends CustomPainter {
  _DeckPainter({
    required this.move,
    required this.behind,
    required this.height,
    required this.card,
    required this.far,
    required this.line,
    required this.edge,
  }) : super(repaint: move);

  final Animation<double> move;
  final int behind;
  final double height;
  final Color card;
  final Color far;
  final Color line;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final t = _gone(move.value);
    // One more comes in at the back while the nearest leaves the row.
    for (var i = behind + 1; i >= 1; i--) {
      final depth = i - t;
      final alpha = i > behind ? t : 1.0;
      if (alpha <= 0) continue;
      final near = (1 - depth).clamp(0.0, 1.0);
      final inset = size.width * DesignTokens.cardStackInset * depth;
      final shape = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          inset,
          depth * CardStack._step,
          size.width - 2 * inset,
          height,
        ),
        const Radius.circular(Radii.cardLarge),
      );
      final fill = Color.lerp(far, card, near)!;
      final stroke = Color.lerp(edge, line, near)!;
      canvas.drawRRect(
        shape,
        Paint()..color = stroke.withValues(alpha: stroke.a * alpha),
      );
      canvas.drawRRect(
        shape.deflate(1),
        Paint()..color = fill.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_DeckPainter old) =>
      old.behind != behind ||
      old.height != height ||
      old.card != card ||
      old.far != far ||
      old.line != line ||
      old.edge != edge;
}

/// Covers the coming card's content with the card colour and clears early on
/// the way, so it is there before the card is.
class _VeilPainter extends CustomPainter {
  _VeilPainter({required this.move, required this.color})
    : super(repaint: move);

  final Animation<double> move;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = _gone(move.value);
    final alpha = (1 - (t - 0.05) / 0.5).clamp(0.0, 1.0);
    if (alpha == 0) return;
    canvas.drawRect(
      (Offset.zero & size).deflate(Spacing.lg),
      Paint()..color = color.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_VeilPainter old) => old.color != color;
}

/// Which card is in front; a tap brings the next.
class _Dots extends StatelessWidget {
  const _Dots({
    required this.count,
    required this.active,
    required this.label,
    required this.onNext,
    required this.onPrevious,
  });

  final int count;
  final int active;
  final String label;
  final VoidCallback onNext;
  final VoidCallback onPrevious;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: 'Cards',
      value: '$label, ${active + 1} of $count',
      increasedValue: 'Next card',
      decreasedValue: 'Previous card',
      onTap: onNext,
      onIncrease: onNext,
      onDecrease: onPrevious,
      child: GestureDetector(
        key: const Key('home-stack-dots'),
        behavior: HitTestBehavior.opaque,
        onTap: onNext,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: Sizes.minTap,
            minHeight: Sizes.minTap,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              for (var i = 0; i < count; i++)
                AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.ease,
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                  width: i == active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == active ? colors.accent : colors.track,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
