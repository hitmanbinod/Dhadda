import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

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

  void paint(Canvas canvas, Offset at, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '\u2026',
    )..layout(maxWidth: box.width + 1);
    painter.paint(canvas, at + Offset(0, (box.height - painter.height) / 2));
    painter.dispose();
  }
}

/// The two texts of a flight as pictures, drawn once before it starts. Text
/// drawn live at a new size and colour is laid out, and its letters drawn
/// again, on every frame.
class _Flight {
  _Flight._(this.name, this.filter, this.label, this.same, this.grow);

  factory _Flight(
    _Run? name,
    List<_Run> filter,
    Size size,
    Color ink,
    double ratio,
  ) {
    ui.Image picture(Size size, void Function(Canvas canvas) draw) {
      final recorder = ui.PictureRecorder();
      draw(Canvas(recorder)..scale(ratio));
      final picture = recorder.endRecording();
      final image = picture.toImageSync(
        math.max(1, (size.width * ratio).ceil()),
        math.max(1, (size.height * ratio).ceil()),
      );
      picture.dispose();
      return image;
    }

    // The filter's own label: its longest text (the others are its icons).
    final label = filter.reduce(
      (a, b) => b.text.length > a.text.length ? b : a,
    );
    final to = label.style.color ?? ink;
    return _Flight._(
      name == null
          ? null
          : picture(
              name.box.size,
              (c) => name.paint(c, Offset.zero, name.style.color ?? to),
            ),
      picture(size, (c) {
        for (final run in filter) {
          run.paint(c, run.box.topLeft, to);
        }
      }),
      label.box,
      name?.text == label.text,
      (label.style.fontSize ?? 1) /
          (name?.style.fontSize ?? label.style.fontSize ?? 1),
    );
  }

  /// The tapped name; null when a bar was tapped.
  final ui.Image? name;

  /// Everything written on the filter, at the filter's own size.
  final ui.Image filter;

  /// Where the filter's label stands in it.
  final Rect label;

  /// The name and the label are the same word; [grow] is the size it lands
  /// at against the size it leaves with.
  final bool same;
  final double grow;

  void dispose() {
    name?.dispose();
    filter.dispose();
  }
}

/// The open tab as it looks now, small, and where it stands on the screen.
/// Whoever asked for it disposes [image].
typedef PagePicture = ({ui.Image image, Rect at});

/// The tab pages, and the one motion that leads from a tap on one tab to
/// another tab ("Food" on Insights to History filtered to Food).
///
/// A plain [index] change swaps the page in one frame, as a tap on the bottom
/// bar does. A change announced with [TabCarryState.begin] is carried:
///
/// 1. the destination is there at once, gliding in from its own side of the
///    tab bar,
/// 2. the page left, now a picture, fades off it toward the other side,
/// 3. the tapped name (or a day's bar) travels to the filter it set, and is
///    that filter once it is there. Nothing else marks it.
///
/// Built to stay smooth on slow phones:
/// - The destination is rebuilt and laid out before the clock starts, so the
///   heaviest frame is never a frame of the motion.
/// - Only one page is ever painted, in its own layer that just moves. The one
///   being left is a picture: one quad, no opacity layer.
/// - Name and filter are two shapes and two pictures in one painter; no widget
///   rebuilds while they move.
/// - A slow frame pauses the clock; the motion never skips ahead.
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

  /// For a figure that rolls to its new value on a page being carried in: how
  /// long the page left still covers it, and how long the name flies after
  /// that. Null when nothing is being carried.
  static (double wait, double roll)? arrival(BuildContext context) =>
      maybeOf(context)?._pending == null
      ? null
      : (
          DesignTokens.motionCarryOut,
          DesignTokens.motionCarryFlyDelay +
              DesignTokens.motionCarryFly -
              DesignTokens.motionCarryOut,
        );

  /// The page is being prepared out of sight: settle at once, don't animate.
  static bool arriving(BuildContext context) =>
      maybeOf(context)?._pending != null;

  @override
  State<TabCarry> createState() => TabCarryState();
}

class _Plan {
  _Plan({this.target, this.source});

  final CarryTo? target;
  final _Source? source;
}

class TabCarryState extends State<TabCarry>
    with SingleTickerProviderStateMixin {
  /// Milliseconds into the carry.
  final ValueNotifier<double> _at = ValueNotifier(0);
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  /// The most one frame moves the clock. The page's first frame can be slow;
  /// the carry then goes on from where it was instead of skipping ahead.
  static const double _step = 1000 / 30;

  final GlobalKey _pages = GlobalKey();
  final Map<CarryTo, _CarryTargetState> _targets = {};
  final ValueNotifier<CarryTo?> _hidden = ValueNotifier(null);

  _Source? _armed;

  /// Announced, and not yet moving.
  _Plan? _pending;
  _Plan? _running;
  late int _shown = widget.index;
  int _dir = 1;

  _Flight? _flight;

  /// The page being left, as it looked. The new page is there under it from
  /// the first frame, so its slow first paint comes before anything moves and
  /// the screen is never empty in between.
  ui.Image? _left;

  static const double _out = DesignTokens.motionCarryOut;
  static const double _in = DesignTokens.motionCarryIn;
  static const double _flyFrom = DesignTokens.motionCarryFlyDelay;
  static const double _fly = DesignTokens.motionCarryFly;

  double get _total => _flight != null ? _flyFrom + _fly : _in;

  /// A picture of the open tab at a third of its size, for glass that is going
  /// to blur it. Null while there is nothing to take one of.
  PagePicture? picture() {
    final pages = _pages.currentContext?.findRenderObject();
    if (pages is! RenderRepaintBoundary || !pages.attached || leaving) {
      return null;
    }
    try {
      return (
        image: pages.toImageSync(pixelRatio: 0.33),
        at: pages.localToGlobal(Offset.zero) & pages.size,
      );
    } catch (_) {
      // Not painted yet: the glass is a plain fill then.
      return null;
    }
  }

  /// True until the old page has gone: a second tap on it is ignored.
  bool get leaving => _pending != null;

  /// Announces that the next [TabCarry.index] change comes from a tap that
  /// leads somewhere, or from Back. [target] is the [CarryTarget] it sets, if
  /// any.
  void begin({CarryTo? target}) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _pending = _Plan(target: target, source: target == null ? null : _armed);
  }

  /// Drops a carry that was announced and has not started: the next change of
  /// tab is a plain one.
  void cancel() => _pending = null;

  @override
  void didUpdateWidget(TabCarry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    final plan = _pending;
    if (plan == null) {
      _cut();
      return;
    }
    _ticker.stop();
    _land();
    _running = null;
    _shown = oldWidget.index;
    _dir = widget.index > oldWidget.index ? 1 : -1;
    // Its new content is laid out by the end of this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare(plan));
  }

  void _prepare(_Plan plan) {
    if (!mounted || _pending != plan) return;
    if (_shown == widget.index) return _cut();
    reveal(plan.target);
    // The filter row may just have moved: read it after one more layout.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _start(plan))
      ..scheduleFrame();
  }

  void _start(_Plan plan) {
    if (!mounted || _pending != plan) return;
    final target = _targets[plan.target]?.context.findRenderObject();
    final source = plan.source;
    final runs = source != null && target is RenderBox && target.attached
        ? _Run.of(target)
        : const <_Run>[];
    final pages =
        _pages.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    setState(() {
      _left = pages.toImageSync(pixelRatio: ratio);
      _shown = widget.index;
      _pending = null;
      _running = plan;
      _flight = runs.isEmpty
          ? null
          : _Flight(
              source!.run,
              runs,
              (target! as RenderBox).size,
              AppColors.of(context).accent,
              ratio,
            );
    });
    if (_flight != null) _hidden.value = plan.target;
    ScrollActivityScope.maybeOf(context)
        ?.hold(Duration(milliseconds: _total.round()));
    _at.value = 0;
    _last = Duration.zero;
    _ticker
      ..stop()
      ..start();
  }

  void _onTick(Duration elapsed) {
    final passed = (elapsed - _last).inMicroseconds / 1000;
    _last = elapsed;
    _at.value += math.min(passed, _step);
    if (_at.value >= _total) _finish();
  }

  void _land() {
    _flight?.dispose();
    _flight = null;
    _left?.dispose();
    _left = null;
  }

  void _finish() {
    _ticker.stop();
    setState(() {
      _running = null;
      _land();
    });
    _hidden.value = null;
  }

  void _cut() {
    _ticker.stop();
    _pending = null;
    _running = null;
    _land();
    _shown = widget.index;
    // Its listeners may be building right now.
    if (_hidden.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _running == null) _hidden.value = null;
      });
    }
  }

  /// Scrolls the filter row just enough to show [target] in full.
  void reveal(CarryTo? target) {
    final context = _targets[target]?.context;
    if (context == null) return;
    final position = Scrollable.maybeOf(context)?.position;
    final box = context.findRenderObject();
    if (position == null || position.axis != Axis.horizontal || box == null) {
      return;
    }
    final end = RenderAbstractViewport.of(box).getOffsetToReveal(box, 1).offset;
    position.jumpTo(end.clamp(0.0, position.maxScrollExtent));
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

  /// How far along the glide is, 0 to 1.
  double get _glide => const CriticallyDampedCurve().transform(
    (_at.value / _in).clamp(0.0, 1.0),
  );

  double _slide() => _running == null
      ? 0
      : _dir * DesignTokens.motionCarryEnter * (1 - _glide);

  @override
  void dispose() {
    _ticker.dispose();
    _at.dispose();
    _land();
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
              animation: _at,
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

/// Everything that moves over the page: the page being left and the carried
/// name.
class _CarryPainter extends CustomPainter {
  _CarryPainter(this.carry, {required this.accent, required this.chip})
    : super(repaint: carry._at);

  final TabCarryState carry;
  final Color accent;
  final Color chip;

  static const Curve _travel = Cubic(0.4, 0, 0.2, 1);

  static double _part(double t, double from, double length) =>
      ((t - from) / length).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final plan = carry._running;
    if (plan == null) return;
    final t = carry._at.value;
    final left = carry._left;
    if (left != null) {
      final dx = -carry._dir * DesignTokens.motionCarryLeave * carry._glide;
      _picture(
        canvas,
        left,
        Offset(dx, 0) & size,
        1 - Curves.easeOut.transform(_part(t, 0, TabCarryState._out)),
      );
    }
    final flight = carry._flight;
    final target = carry._targets[plan.target];
    if (flight == null || target == null) return;
    final landing = carry._measure(target.context);
    if (landing != null) _name(canvas, plan.source!, flight, landing, t);
  }

  void _name(
    Canvas canvas,
    _Source source,
    _Flight flight,
    Rect landing,
    double t,
  ) {
    final from = source.measure();
    if (from == null) return;
    final bar = flight.name == null;
    final label = flight.label;
    // A name starts as the finished pill, invisible, with its label exactly
    // over the name. A bar starts as the bar.
    final start = bar
        ? from
        : (Offset(from.left - label.left, from.center.dy - label.center.dy) &
              landing.size);
    final p = _travel.transform(
      _part(t, TabCarryState._flyFrom, TabCarryState._fly),
    );
    final box = Rect.lerp(start, landing, p)!;
    final radius = Radius.circular(
      bar
          ? source.radius + (landing.height / 2 - source.radius) * p
          : landing.height / 2,
    );
    final solid = _part(t, TabCarryState._flyFrom, TabCarryState._out);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, radius),
      Paint()
        ..color = source.fill == null
            ? chip.withValues(alpha: solid)
            : Color.lerp(source.fill, chip, p)!,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(0.5), radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = accent.withValues(alpha: bar ? p : solid),
    );

    if (bar) {
      // The date appears once the bar is wide enough to hold it.
      final at = landing.shift(box.center - landing.center);
      _picture(canvas, flight.filter, at, _part(p, 0.55, 0.35));
      return;
    }
    final change = _part(t, TabCarryState._flyFrom, TabCarryState._fly * 0.6);
    // Both are scaled about the middle of the label's left edge, so the word
    // stays on its line.
    final anchor = box.topLeft + label.centerLeft;
    // The same word takes the filter's size on the way.
    final size = flight.same ? 1 + (flight.grow - 1) * change : 1.0;
    final k = flight.same ? size / flight.grow : 1.0;
    _picture(
      canvas,
      flight.filter,
      anchor - label.centerLeft * k & landing.size * k,
      flight.same ? change : _part(change, 0.4, 0.6),
    );
    _picture(
      canvas,
      flight.name!,
      anchor - Offset(0, from.height * size / 2) & from.size * size,
      1 - (flight.same ? _part(change, 0.5, 0.5) : _part(change, 0, 0.5)),
    );
  }

  static void _picture(Canvas canvas, ui.Image image, Rect at, double alpha) {
    if (alpha <= 0) return;
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      at,
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = const Color(0xFF000000).withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_CarryPainter old) =>
      accent != old.accent || chip != old.chip;
}
