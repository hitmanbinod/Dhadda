import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/page_transition.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import 'app_filter_chip.dart';
import 'scroll_activity.dart';

/// Marks the text a tap carries to its filter: the name inside a tappable row
/// or cell. See [TabCarry.from].
class CarryLabel extends StatelessWidget {
  const CarryLabel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// The parts of History a tap can set.
enum CarryTo { date, type, category, payment, account, sort }

/// Marks where a carried tap lands: one of History's pills, or its sort
/// button. Hidden while the carried name is still on its way to it.
class CarryTarget extends StatefulWidget {
  const CarryTarget({super.key, required this.id, required this.child});

  final CarryTo id;
  final Widget child;

  @override
  State<CarryTarget> createState() => _CarryTargetState();
}

class _CarryTargetState extends State<CarryTarget> {
  TabCarryState? _carry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _carry = TabCarry.maybeOf(context);
    _carry?._targets[widget.id] = this;
  }

  @override
  void dispose() {
    if (_carry?._targets[widget.id] == this) _carry?._targets.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final carry = _carry;
    if (carry == null) return widget.child;
    return ValueListenableBuilder<CarryTo?>(
      valueListenable: carry._hidden,
      child: widget.child,
      // 0 paints nothing and 1 adds no layer, so this never costs a frame.
      builder: (context, hidden, child) => Opacity(
        opacity: hidden == widget.id ? 0 : 1,
        alwaysIncludeSemantics: true,
        child: child,
      ),
    );
  }
}

/// What was tapped: a name, or a plain shape such as a day's bar.
class _Source {
  const _Source({required this.measure, this.run, this.fill, this.radius = 0});

  /// Its box in the pages' own coordinates; null once it is gone.
  final Rect? Function() measure;
  final _Run? run;
  final Color? fill;
  final double radius;
}

/// One line of text exactly as it is drawn on the screen.
class _Run {
  const _Run(this.text, this.style, this.scaler, this.box);

  final String text;
  final TextStyle style;
  final TextScaler scaler;

  /// Relative to the widget it was read from.
  final Rect box;

  static List<_Run> of(RenderObject root) {
    final runs = <_Run>[];
    void visit(RenderObject node) {
      if (node is RenderParagraph) {
        runs.add(
          _Run(
            node.text.toPlainText(includeSemanticsLabels: false),
            node.text.style ?? const TextStyle(),
            node.textScaler,
            node.localToGlobal(Offset.zero, ancestor: root) & node.size,
          ),
        );
        return;
      }
      node.visitChildren(visit);
    }

    visit(root);
    return runs;
  }

  void paint(Canvas canvas, Offset at, Color color, [double scale = 1]) {
    if (color.a == 0) return;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style.copyWith(color: color)),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '\u2026',
    )..layout(maxWidth: box.width + 1);
    canvas.save();
    // Scaled about the middle of its left edge, so it stays on its line.
    canvas.translate(at.dx, at.dy + box.height / 2);
    canvas.scale(scale);
    painter.paint(canvas, Offset(0, -painter.height / 2));
    canvas.restore();
    painter.dispose();
  }
}

/// The tab pages, and the one motion that leads from a tap on one tab to
/// another tab ("Food" on Insights to History filtered to Food).
///
/// A plain [index] change swaps the page in one frame, as a tap on the bottom
/// bar does. A change announced with [TabCarryState.begin] is carried:
///
/// 1. the page fades toward the side it came from,
/// 2. the destination glides in from its own side of the tab bar, top first,
/// 3. the tapped name (or a day's bar) travels to the filter it set,
/// 4. that filter glows once.
///
/// Built to stay smooth on slow phones:
/// - The destination is rebuilt and laid out before the clock starts, so the
///   heaviest frame is never a frame of the motion.
/// - Only one page is ever painted, in its own layer that just moves.
/// - Nothing fades through an opacity layer. A page fades by drawing the page
///   colour over it: one quad.
/// - Name, filter and glow are a few shapes in one painter; no widget
///   rebuilds while they move, except the single page swap.
/// - The bottom bar's glass is flat meanwhile.
///
/// Reduced motion: no carry, the page swaps at once.
class TabCarry extends StatefulWidget {
  const TabCarry({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  static TabCarryState? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_CarryScope>()?.state;

  /// Runs [onTap] with the [CarryLabel] under [context] as what was tapped, or
  /// the box [rect] of [context]'s own (a day's bar in [fill]).
  static void from(
    BuildContext context,
    VoidCallback onTap, {
    Rect? rect,
    Color? fill,
    double radius = 0,
  }) {
    final carry = maybeOf(context);
    if (carry == null) return onTap();
    carry._armed = rect == null
        ? carry._labelUnder(context)
        : _Source(
            measure: () => carry._measure(context, rect),
            fill: fill,
            radius: radius,
          );
    try {
      onTap();
    } finally {
      carry._armed = null;
    }
  }

  /// How long after now a page being carried in can be seen. Zero otherwise.
  /// A figure that rolls to its new value waits this long, so it is seen.
  static Duration arrivalDelay(BuildContext context) =>
      maybeOf(context)?._pending != null
      ? Duration(milliseconds: (DesignTokens.motionCarryOut * 2).round())
      : Duration.zero;

  /// The page is being prepared out of sight: settle at once, don't animate.
  static bool arriving(BuildContext context) =>
      maybeOf(context)?._pending != null;

  @override
  State<TabCarry> createState() => TabCarryState();
}

class _Plan {
  _Plan({this.target, this.source, this.back = false, this.wait});

  final CarryTo? target;
  final _Source? source;
  final bool back;

  /// The page is already there: only the glow plays, after this many
  /// milliseconds.
  final double? wait;
}

class TabCarryState extends State<TabCarry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this)
    ..addListener(_onTick)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });

  final GlobalKey _pages = GlobalKey();
  final Map<CarryTo, _CarryTargetState> _targets = {};
  final ValueNotifier<CarryTo?> _hidden = ValueNotifier(null);

  _Source? _armed;

  /// Where the last carry started, for the glow on the way back.
  _Source? _origin;

  /// Announced, and not yet moving.
  _Plan? _pending;
  _Plan? _running;
  late int _shown = widget.index;
  int _dir = 1;

  /// What the filter looks like where it lands, read once.
  List<_Run> _landing = const [];

  static const double _out = DesignTokens.motionCarryOut;
  static const double _in = DesignTokens.motionCarryIn;
  static const double _lag = DesignTokens.motionCarryLag;
  static const double _flyFrom = DesignTokens.motionCarryFlyDelay;
  static const double _fly = DesignTokens.motionCarryFly;
  static const double _glow = DesignTokens.motionCarryGlow;

  bool get _flies => _running?.source != null && _landing.isNotEmpty;
  double get _glowAt =>
      _running?.wait ?? (_flies ? _flyFrom + _fly : _out + _in * 0.6);
  double get _ms => _clock.value * (_glowAt + _glow);

  /// True until the old page has gone: a second tap on it is ignored.
  bool get leaving =>
      _pending != null || (_running != null && _shown != widget.index);

  /// Announces that the next [TabCarry.index] change comes from a tap that
  /// leads somewhere. [target] is the [CarryTarget] it sets, if any; [back]
  /// returns to where the last one started.
  void begin({CarryTo? target, bool back = false}) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _pending = _Plan(
      target: target,
      source: back || target == null ? null : _armed,
      back: back,
    );
    if (!back) _origin = _armed;
  }

  /// Drops a carry that was announced and has not started: the next change of
  /// tab is a plain one.
  void cancel() => _pending = null;

  /// Glows [target] once on the page that is already open, after [wait] (a
  /// page above it is still leaving).
  void point(CarryTo target, {required double wait}) {
    if (_pending != null) return;
    _reveal(target);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _origin = null;
    setState(() => _running = _Plan(target: target, wait: wait));
    _clock
      ..duration = Duration(milliseconds: (wait + _glow).round())
      ..forward(from: 0);
  }

  @override
  void didUpdateWidget(TabCarry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final plan = _pending;
    if (plan == null) {
      _cut();
      return;
    }
    _clock.stop();
    _running = null;
    _shown = oldWidget.index;
    _dir = widget.index > oldWidget.index ? 1 : -1;
    // Its new content is laid out by the end of this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare(plan));
  }

  void _prepare(_Plan plan) {
    if (!mounted || _pending != plan) return;
    if (_shown == widget.index) return _cut();
    _reveal(plan.target);
    // The filter row may just have moved: read it after one more layout.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _start(plan))
      ..scheduleFrame();
  }

  void _start(_Plan plan) {
    if (!mounted || _pending != plan) return;
    final target = _targets[plan.target]?.context.findRenderObject();
    setState(() {
      _pending = null;
      _running = plan;
      _landing = plan.source != null && target != null && target.attached
          ? _Run.of(target)
          : const [];
    });
    if (_flies) _hidden.value = plan.target;
    final total = Duration(milliseconds: (_glowAt + _glow).round());
    ScrollActivityScope.maybeOf(context)?.hold(total);
    _clock
      ..duration = total
      ..forward(from: 0);
  }

  void _onTick() {
    if (_running == null) return;
    if (_shown != widget.index && _ms >= _out) {
      setState(() => _shown = widget.index);
    }
    if (_hidden.value != null && _ms >= _glowAt) _hidden.value = null;
  }

  void _finish() {
    if (!mounted) return;
    setState(() {
      _shown = widget.index;
      _running = null;
      _landing = const [];
    });
    _hidden.value = null;
  }

  void _cut() {
    _clock.stop();
    _pending = null;
    _running = null;
    _landing = const [];
    _shown = widget.index;
    // Its listeners may be building right now.
    if (_hidden.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _running == null) _hidden.value = null;
      });
    }
  }

  /// Scrolls the filter row just enough to show [target] in full.
  void _reveal(CarryTo? target) {
    final context = _targets[target]?.context;
    if (context == null) return;
    final position = Scrollable.maybeOf(context)?.position;
    final box = context.findRenderObject();
    if (position == null || position.axis != Axis.horizontal || box == null) {
      return;
    }
    final end = RenderAbstractViewport.of(box).getOffsetToReveal(box, 1).offset;
    position.jumpTo(
      math.max(0.0, end + AppFilterChip.gap).clamp(0.0, position.maxScrollExtent),
    );
  }

  Rect? _measure(BuildContext context, [Rect? part]) {
    if (!context.mounted) return null;
    final pages = _pages.currentContext?.findRenderObject();
    final box = context.findRenderObject();
    if (pages == null || box is! RenderBox || !box.attached) return null;
    final rect = part ?? (Offset.zero & box.size);
    return rect.shift(box.localToGlobal(Offset.zero, ancestor: pages));
  }

  _Source? _labelUnder(BuildContext context) {
    Element? label;
    void visit(Element e) {
      if (label != null) return;
      if (e.widget is CarryLabel) {
        label = e;
      } else {
        e.visitChildren(visit);
      }
    }

    context.visitChildElements(visit);
    final found = label;
    final box = found?.findRenderObject();
    if (found == null || box == null) return null;
    final runs = _Run.of(box);
    if (runs.isEmpty) return null;
    return _Source(measure: () => _measure(found), run: runs.first);
  }

  double _slide() {
    if (_running == null || _running!.wait != null) return 0;
    final t = _ms;
    if (_shown != widget.index) {
      return -_dir *
          DesignTokens.motionCarryLeave *
          Curves.easeIn.transform((t / _out).clamp(0.0, 1.0));
    }
    return _dir *
        DesignTokens.motionCarryEnter *
        (1 -
            const CriticallyDampedCurve().transform(
              ((t - _out) / (_in + _lag)).clamp(0.0, 1.0),
            ));
  }

  @override
  void dispose() {
    _clock.dispose();
    _hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _CarryScope(
      state: this,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: AnimatedBuilder(
              animation: _clock,
              child: RepaintBoundary(
                key: _pages,
                child: IndexedStack(index: _shown, children: widget.children),
              ),
              builder: (context, child) => Transform.translate(
                offset: Offset(_slide(), 0),
                child: child,
              ),
            ),
          ),
          if (_running != null)
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _CarryPainter(
                    this,
                    page: colors.background,
                    accent: colors.accent,
                    chip: AppFilterChip.solidAccentFill(
                      colors.accent,
                      Theme.of(context).colorScheme.surface,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CarryScope extends InheritedWidget {
  const _CarryScope({required this.state, required super.child});

  final TabCarryState state;

  @override
  bool updateShouldNotify(_CarryScope old) => state != old.state;
}

/// Everything that moves over the page: the fade, the carried name and the
/// glow.
class _CarryPainter extends CustomPainter {
  _CarryPainter(
    this.carry, {
    required this.page,
    required this.accent,
    required this.chip,
  }) : super(repaint: carry._clock);

  final TabCarryState carry;
  final Color page;
  final Color accent;
  final Color chip;

  static const Curve _travel = Cubic(0.4, 0, 0.2, 1);

  static double _part(double t, double from, double length) =>
      ((t - from) / length).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final plan = carry._running;
    if (plan == null) return;
    final t = carry._ms;
    if (plan.wait == null) _fade(canvas, size, t);
    final target = carry._targets[plan.target];
    final landing = target == null ? null : carry._measure(target.context);
    if (carry._flies && landing != null && t < carry._glowAt) {
      _name(canvas, plan.source!, landing, t);
    }
    final glow = _part(t, carry._glowAt, TabCarryState._glow);
    if (glow > 0 && glow < 1) {
      final at = plan.back ? carry._origin?.measure()?.inflate(4) : landing;
      if (at != null) _halo(canvas, at, glow);
    }
  }

  /// The page colour over the page. Coming in, the top clears first.
  void _fade(Canvas canvas, Size size, double t) {
    final area = Offset.zero & size;
    if (carry._shown != carry.widget.index) {
      final a = Curves.easeIn.transform(_part(t, 0, TabCarryState._out));
      canvas.drawRect(area, Paint()..color = page.withValues(alpha: a));
      return;
    }
    double left(double delay) =>
        1 -
        Curves.easeOut.transform(
          _part(t, TabCarryState._out + delay, TabCarryState._in),
        );
    final top = left(0), bottom = left(TabCarryState._lag);
    if (bottom <= 0) return;
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [page.withValues(alpha: top), page.withValues(alpha: bottom)],
        ).createShader(area),
    );
  }

  void _name(Canvas canvas, _Source source, Rect landing, double t) {
    final from = source.measure();
    if (from == null) return;
    final runs = carry._landing;
    // The filter's own label: its longest text (the others are its icons).
    final label = runs.reduce((a, b) => b.text.length > a.text.length ? b : a);
    final run = source.run;
    // A name starts as the finished pill, invisible, with its label exactly
    // over the name. A bar starts as the bar.
    final start = run == null
        ? from
        : (Offset(
                from.left - label.box.left,
                from.center.dy - label.box.center.dy,
              ) &
              landing.size);
    final p = _travel.transform(
      _part(t, TabCarryState._flyFrom, TabCarryState._fly),
    );
    final box = Rect.lerp(start, landing, p)!;
    final radius = Radius.circular(
      run == null
          ? source.radius + (landing.height / 2 - source.radius) * p
          : landing.height / 2,
    );
    final solid = _part(t, TabCarryState._flyFrom, TabCarryState._out);
    final fill = source.fill == null
        ? chip.withValues(alpha: solid)
        : Color.lerp(source.fill, chip, p)!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, radius),
      Paint()..color = fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(0.5), radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = accent.withValues(alpha: run == null ? p : solid),
    );

    final to = label.style.color ?? accent;
    if (run == null) {
      // The date appears once the bar is wide enough to hold it.
      final a = _part(p, 0.55, 0.35);
      final shift = box.center - landing.center;
      for (final r in runs) {
        r.paint(
          canvas,
          landing.topLeft + shift + r.box.topLeft,
          to.withValues(alpha: a),
        );
      }
      return;
    }
    final change = _part(t, TabCarryState._flyFrom, TabCarryState._fly * 0.6);
    final color = run.style.color ?? to;
    if (run.text == label.text) {
      // The same word: one text that takes the filter's size and colour.
      final size = (run.style.fontSize ?? 1) / (label.style.fontSize ?? 1);
      label.paint(
        canvas,
        box.topLeft + label.box.topLeft,
        Color.lerp(color, to, change)!,
        size + (1 - size) * change,
      );
    } else {
      final middle = box.top + label.box.center.dy;
      run.paint(
        canvas,
        Offset(box.left + label.box.left, middle - run.box.height / 2),
        color.withValues(alpha: 1 - _part(change, 0, 0.5)),
      );
      label.paint(
        canvas,
        box.topLeft + label.box.topLeft,
        to.withValues(alpha: _part(change, 0.4, 0.6)),
      );
    }
    for (final r in runs) {
      if (r == label) continue;
      r.paint(
        canvas,
        box.topLeft + r.box.topLeft,
        to.withValues(alpha: _part(change, 0.4, 0.6)),
      );
    }
  }

  /// One soft ring that swells and is gone; the filter stays readable.
  void _halo(Canvas canvas, Rect at, double t) {
    final strength = t < 0.3 ? t / 0.3 : 1 - (t - 0.3) / 0.7;
    final spread = DesignTokens.motionCarryGlowSpread * Curves.easeOut.transform(t);
    final ring = at.inflate(spread);
    canvas.drawRRect(
      RRect.fromRectAndRadius(ring, Radius.circular(ring.shortestSide / 2)),
      Paint()
        ..color = accent.withValues(
          alpha: DesignTokens.motionCarryGlowAlpha * strength,
        ),
    );
  }

  @override
  bool shouldRepaint(_CarryPainter old) =>
      page != old.page || accent != old.accent || chip != old.chip;
}
