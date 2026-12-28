import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import 'app_card.dart';
import 'glance_card.dart';
import 'scroll_activity.dart';
import 'section_header.dart';

/// One card of a [CardStack].
typedef StackedCard = ({String id, String title, GlanceData data});

/// Home's small cards in one place: one card like any other, whose content a
/// sideways swipe changes. The card itself never moves, so it always lines up
/// with its neighbours; it goes round and never changes by itself. A card that
/// opens up makes it taller, and closes as soon as it is swiped. The title
/// names what is shown, the dots beside it are there while they are needed.
/// Holding the card edits the stack.
///
/// Built to cost nothing: at rest only one content exists, while moving two,
/// each in its own layer that only slides. Nothing is rebuilt from frame to
/// frame.
class CardStack extends StatefulWidget {
  const CardStack({super.key, required this.cards, this.onEdit})
    : assert(cards.length > 1, 'one card needs no stack');

  final List<StackedCard> cards;

  /// Opens the editor on the card with this id, and gives back the id of the
  /// one to show afterwards.
  final Future<String?> Function(String id)? onEdit;

  @override
  State<CardStack> createState() => _CardStackState();
}

class _CardStackState extends State<CardStack>
    with SingleTickerProviderStateMixin {
  /// How far the contents have moved: 0 at rest, 1 when the next one is in
  /// place, -1 when the one before it is.
  late final AnimationController _move = AnimationController.unbounded(
    vsync: this,
  )..addListener(_onMove);

  /// The card shown at rest, by id: it stays when others come or go.
  late String _frontId = widget.cards.first.id;
  final Map<String, GlobalKey> _keys = {};

  /// -1, 0 or 1: the side the contents are moving to. The tree changes only
  /// here.
  int _side = 0;
  late final ValueNotifier<int> _named = ValueNotifier(_front);
  final ValueNotifier<bool> _dots = ValueNotifier(true);
  Timer? _dotsOut;

  /// The card in front is opened up; the others never are.
  final ValueNotifier<bool> _open = ValueNotifier(false);
  bool? _seen;
  double _width = 1;

  int get _count => widget.cards.length;
  int get _front {
    final i = widget.cards.indexWhere((c) => c.id == _frontId);
    return i < 0 ? 0 : i;
  }

  int _at(int index) => index % _count;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Coming back to Home shows the dots once more.
    final seen = Visibility.of(context);
    if (seen != _seen && seen) _wake(building: true);
    _seen = seen;
  }

  @override
  void didUpdateWidget(CardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.cards.any((c) => c.id == _frontId)) {
      _frontId = widget.cards.first.id;
      _move.stop();
      _side = 0;
      // Not through the listener: this is already a build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open.value = false;
        if (mounted && !_move.isAnimating) _move.value = 0;
      });
    }
    _named.value = _at(_front + _move.value.round());
  }

  @override
  void dispose() {
    _dotsOut?.cancel();
    _move.dispose();
    _named.dispose();
    _dots.dispose();
    _open.dispose();
    super.dispose();
  }

  void _onMove() {
    final side = _move.value.sign.toInt();
    if (side != _side) setState(() => _side = side);
    _named.value = _at(_front + _move.value.round());
  }

  /// Shows the dots, and lets them go a while after the last touch.
  void _wake({bool building = false}) {
    if (building) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _dots.value = true;
      });
    } else {
      _dots.value = true;
    }
    _dotsOut?.cancel();
    _dotsOut = Timer(
      Duration(milliseconds: DesignTokens.motionCardStackDots.round()),
      () => _dots.value = false,
    );
  }

  void _drag(DragUpdateDetails details) {
    _wake();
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
    _wake();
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
        return; // caught by a finger
      }
    }
    if (!mounted || to == 0) return;
    _frontId = widget.cards[_at(_front + to.toInt())].id;
    _move.value = 0;
  }

  void _step(int way) {
    if (_move.isAnimating || _side != 0) return;
    _open.value = false;
    _settle(way.toDouble());
  }

  Future<void> _edit() async {
    if (_side != 0) return;
    Haptics.tap();
    final id = await widget.onEdit!(_frontId);
    if (!mounted) return;
    if (id != null && widget.cards.any((c) => c.id == id)) {
      if (id != _frontId) _open.value = false;
      setState(() => _frontId = id);
      _named.value = _front;
    }
    _wake();
  }

  /// The app's press, which tells a hold is under way. A card that leads
  /// somewhere already has it.
  Widget _pressable(Widget card, {required bool tapped}) =>
      tapped ? card : GlancePress(open: _open, child: card);

  Widget _content(int index) {
    final card = widget.cards[index];
    return GlanceBody(
      key: _keys.putIfAbsent(card.id, GlobalKey.new),
      data: card.data,
      open: _open,
      padding: kGlancePadding,
    );
  }

  @override
  Widget build(BuildContext context) {
    final front = _front;
    final edit = widget.onEdit;
    final onTap = widget.cards[front].data.onTap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: _named,
          builder: (context, named, _) => SectionHeader(
            widget.cards[_at(named)].title,
            trailing: _Dots(count: _count, active: _at(named), shown: _dots),
          ),
        ),
        const SizedBox(height: AppSpacing.headingToCard),
        LayoutBuilder(
          builder: (context, constraints) {
            _width = constraints.maxWidth + DesignTokens.cardStackGap;
            return Semantics(
              container: true,
              value: '${front + 1} of $_count',
              customSemanticsActions: {
                const CustomSemanticsAction(label: 'Next card'): () => _step(1),
                const CustomSemanticsAction(label: 'Previous card'): () =>
                    _step(-1),
                if (edit != null)
                  const CustomSemanticsAction(label: 'Edit stack'): _edit,
              },
              child: GestureDetector(
                key: const Key('home-card-stack'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onHorizontalDragStart: (_) {
                  _wake();
                  _open.value = false;
                  _move.stop();
                  // The bar's glass stays flat while the content moves.
                  ScrollActivityScope.maybeOf(context)
                      ?.hold(const Duration(milliseconds: 600));
                },
                onHorizontalDragUpdate: _drag,
                onHorizontalDragEnd: (d) => _release(d.primaryVelocity ?? 0),
                onHorizontalDragCancel: () => _release(0),
                onLongPress: edit == null ? null : _edit,
                child: Listener(
                  onPointerDown: (_) => _wake(),
                  child: _pressable(
                    tapped: onTap != null,
                    AppCard(
                      padding: EdgeInsets.zero,
                      onTap: onTap,
                      child: ConstrainedBox(
                        // The card's border is the other 2dp.
                        constraints: BoxConstraints(
                          minHeight: GlanceMetrics.of(context).card - 2,
                        ),
                        child: Stack(
                          fit: StackFit.passthrough,
                          children: [
                            if (_side != 0)
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: ExcludeSemantics(
                                  child: IgnorePointer(
                                    child: _Slide(
                                      move: _move,
                                      from: _side.toDouble(),
                                      width: _width,
                                      child: _content(_at(front + _side)),
                                    ),
                                  ),
                                ),
                              ),
                            // The one that decides how tall the card is.
                            _Slide(
                              move: _move,
                              from: 0,
                              width: _width,
                              child: _content(front),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Moves [child]'s layer; nothing under it is rebuilt or repainted.
class _Slide extends StatelessWidget {
  const _Slide({
    required this.move,
    required this.from,
    required this.width,
    required this.child,
  });

  final Animation<double> move;

  /// Its place at rest, in widths.
  final double from;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: move,
    child: RepaintBoundary(child: child),
    builder: (context, child) => Transform.translate(
      offset: Offset((from - move.value) * width, 0),
      child: child,
    ),
  );
}

/// Which card is shown. Only a sign: the swipe is on the card.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.active, required this.shown});

  final int count;
  final int active;
  final ValueNotifier<bool> shown;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ExcludeSemantics(
      child: ValueListenableBuilder<bool>(
        valueListenable: shown,
        builder: (context, on, child) => AnimatedOpacity(
          key: const Key('home-stack-dots'),
          opacity: on ? 1 : 0,
          duration: Motion.of(context, on ? Motion.fast : Motion.slow),
          curve: Motion.ease,
          child: child,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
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
    );
  }
}
