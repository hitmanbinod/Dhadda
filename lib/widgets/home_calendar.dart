import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../app_dates.dart';
import '../format.dart';
import '../month_dots.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import 'glance_card.dart' show GlanceMetrics;
import 'money_label.dart';
import 'page.dart' show tabScrollBottomPadding;
import 'rolling_amount.dart';
import 'scroll_activity.dart';
import 'spending_calendar.dart' show kCalendarDaySemantics;
import 'tab_carry.dart';

/// Home's Spending calendar: the week on the left, the month on the right with
/// a dot per day that grows with what was spent. The named week is the row in
/// full colour, so the two halves say the same thing.
///
/// A tap opens the month where it stands, with days big enough to pick. One
/// value, 0 to 1, moves everything in between, and one painter draws it:
/// nothing is rebuilt from frame to frame.
class HomeCalendar extends StatefulWidget {
  const HomeCalendar({
    super.key,
    required this.data,
    required this.hidden,
    this.open,
    this.padding = EdgeInsets.zero,
    this.onOpenDay,
  });

  final MonthDots data;

  /// The hide-amounts eye: figures are masked, dots stay.
  final bool hidden;

  /// Whether the month is open, shared with the card around it. Null: a
  /// picture that cannot be opened.
  final ValueNotifier<bool>? open;

  /// The card's own, so that the whole card can be tapped.
  final EdgeInsets padding;

  /// The entries of the picked day were tapped.
  final ValueChanged<DateTime>? onOpenDay;

  @override
  State<HomeCalendar> createState() => _HomeCalendarState();
}

class _HomeCalendarState extends State<HomeCalendar>
    with TickerProviderStateMixin {
  late final AnimationController _p = AnimationController(
    vsync: this,
    value: _opened ? 1 : 0,
    duration: Duration(milliseconds: DesignTokens.motionMonthOpen.round()),
  )..addListener(_followOn);

  /// The colour moving from what was lit to what is.
  late final AnimationController _light = AnimationController(
    vsync: this,
    value: 1,
    duration: Duration(milliseconds: DesignTokens.motionDayTotalFade.round()),
  );
  late final CurvedAnimation _close = CurvedAnimation(
    parent: _p,
    curve: const Interval(0.5, 1),
  );

  /// The picked day, and the one lit before it. Null: the week.
  int? _picked;
  int? _before;

  _Ink? _ink;
  _Shape? _shape;

  /// Scrolls the page along with the opening.
  _Follow? _follow;

  bool get _opened => widget.open?.value ?? false;

  @override
  void initState() {
    super.initState();
    widget.open?.addListener(_onOpen);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Coming back from History finds nothing marked.
    if (!Visibility.of(context)) _picked = _before = null;
  }

  @override
  void didUpdateWidget(HomeCalendar old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) {
      old.open?.removeListener(_onOpen);
      widget.open?.addListener(_onOpen);
      _p.value = _opened ? 1 : 0;
    }
    if (old.data.days.first.date != widget.data.days.first.date ||
        old.data.days.length != widget.data.days.length) {
      _picked = _before = null;
    }
  }

  @override
  void dispose() {
    widget.open?.removeListener(_onOpen);
    _follow?.stop();
    _close.dispose();
    _p.dispose();
    _light.dispose();
    _ink?.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _onOpen() {
    final open = _opened;
    _follow?.stop();
    _follow = null;
    if (open) {
      _ink?.numbers();
      _follow = _measure();
    }
    setState(() {
      _before = _picked;
      if (!open) _picked = null;
    });
    if (_before != _picked) _relight();
    if (_still) {
      _p.value = open ? 1 : 0;
      return;
    }
    ScrollActivityScope.maybeOf(context)?.hold(_p.duration!);
    _p.animateTo(open ? 1 : 0, curve: Motion.ease);
  }

  /// How far the page has to move for the whole month to stand clear of the
  /// bottom bar, without pushing the card's title under the top one. The top
  /// bar rests only fully open or fully collapsed, so a short way is made
  /// long enough to collapse it.
  _Follow? _measure() {
    final scroll = Scrollable.maybeOf(context);
    final box = context.findRenderObject();
    final view = scroll?.context.findRenderObject();
    final shape = _shape;
    if (scroll == null || box is! RenderBox || view is! RenderBox) return null;
    if (shape == null || !box.hasSize) return null;
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    final height = shape.height(1) + widget.padding.vertical;
    final room =
        MediaQuery.paddingOf(context).top +
        TopBarTokens.collapsedHeight +
        Spacing.xxl;
    final page = scroll.position;
    final short =
        top + height - (view.size.height - tabScrollBottomPadding(context));
    if (short <= 0) return null;
    final way = math.min(
      math.max(short, TopBarTokens.collapseRange - page.pixels),
      top - room,
    );
    return way <= 0 ? null : _Follow.start(page, way, _p.value);
  }

  void _followOn() {
    final follow = _follow;
    if (follow == null) return;
    follow.to(_p.value);
    if (_p.value < 1) return;
    _follow = null;
    // The page is as long as the open month only after this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      follow
        ..to(1)
        ..stop();
    });
  }

  void _relight() => _still ? _light.value = 1 : _light.forward(from: 0);

  void _pick(int day) {
    Haptics.selection();
    setState(() {
      _before = _picked;
      _picked = day == _picked ? null : day;
    });
    _relight();
  }

  void _toggle() {
    Haptics.selection();
    widget.open!.value = !_opened;
  }

  void _tap(TapUpDetails details) {
    if (!_opened) return _toggle();
    final day = _shape!.dayAt(details.localPosition - widget.padding.topLeft);
    if (day != null && _canPick(widget.data.days[day])) _pick(day);
  }

  static bool _canPick(DotDay d) => !d.future && !d.outside;

  String _money(int cents) => moneyOrHidden(cents / 100, widget.hidden);

  static String _entries(int n) => n == 1 ? '1 entry' : '$n entries';

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final metrics = GlanceMetrics.of(context);
    final scaler = TextScaler.linear(
      MediaQuery.textScalerOf(context).scale(14) / 14,
    ).clamp(maxScaleFactor: metrics.scale);
    // Painted text does not inherit the app's font by itself.
    final font = DefaultTextStyle.of(context).style.fontFamily;
    if (_ink case final old?
        when old.data != widget.data ||
            old.colors != colors ||
            old.scaler != scaler ||
            old.font != font) {
      // The painter that used it is replaced in this same build.
      old.dispose();
      _ink = null;
    }
    final ink = _ink ??= _Ink(widget.data, colors, scaler, font);
    if (_opened) ink.numbers();

    return LayoutBuilder(
      builder: (context, constraints) {
        final shape = _shape = _Shape(
          width: constraints.maxWidth - widget.padding.horizontal,
          closed: metrics.card - 2 - 2 * Spacing.lg,
          scale: metrics.scale,
          rows: widget.data.rows,
        );
        final face = RepaintBoundary(
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  key: const Key('home-calendar-dots'),
                  painter: _DotsPainter(
                    data: widget.data,
                    shape: shape,
                    ink: ink,
                    colors: colors,
                    origin: widget.padding.topLeft,
                    picked: _picked,
                    before: _before,
                    p: _p,
                    light: _light,
                    describe: _opened ? _describe : null,
                    onPick: _pick,
                  ),
                ),
              ),
              Positioned(
                left: widget.padding.left,
                top: widget.padding.top,
                width: shape.textWidth,
                height: shape.closed,
                child: AnimatedBuilder(
                  animation: _p,
                  child: _words(colors, scaler),
                  builder: (context, words) =>
                      Align(alignment: Alignment(-1, -_p.value), child: words),
                ),
              ),
              if (widget.open != null)
                Positioned(
                  top: widget.padding.top - 13,
                  right: widget.padding.right - 12,
                  child: IgnorePointer(
                    ignoring: !_opened,
                    child: FadeTransition(
                      opacity: _close,
                      child: Semantics(
                        button: true,
                        label: 'Close the month',
                        onTap: _toggle,
                        excludeSemantics: true,
                        child: GestureDetector(
                          key: const Key('home-calendar-close'),
                          behavior: HitTestBehavior.opaque,
                          onTap: _toggle,
                          child: SizedBox.square(
                            dimension: Sizes.minTap,
                            child: Icon(
                              AppIcons.chevronUp,
                              size: 24,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        final sized = AnimatedBuilder(
          animation: _p,
          child: face,
          builder: (context, face) => SizedBox(
            height: shape.height(_p.value) + widget.padding.vertical,
            child: face,
          ),
        );
        if (widget.open == null) return ExcludeSemantics(child: sized);
        final touch = GestureDetector(
          key: const Key('home-calendar'),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: _tap,
          child: sized,
        );
        if (_opened) return touch;
        final data = widget.data;
        return Semantics(
          container: true,
          button: true,
          label: [
            data.label,
            _money(data.weekCents),
            if (data.note.isNotEmpty) data.note,
          ].join(', '),
          onTapHint: 'open the month',
          onTap: _toggle,
          excludeSemantics: true,
          child: touch,
        );
      },
    );
  }

  String _describe(DotDay d) => [
    appDayWithWeekday(d.date),
    if (d.cents > 0) _money(d.cents) else 'nothing spent',
    if (d.entries > 0) _entries(d.entries),
  ].join(', ');

  /// "55% less" over "than last week", not a lone "week" on the second line.
  static String _wrapped(String note, TextScaler scaler) =>
      scaler.scale(1) > 1.2
      ? note
      : note.replaceFirst('than last week', 'than\u00A0last\u00A0week');

  /// The left side: whose figure it is, the figure, one line about it.
  Widget _words(AppColors colors, TextScaler scaler) {
    final data = widget.data;
    final day = _picked == null ? null : data.days[_picked!];
    final cents = day?.cents ?? data.weekCents;
    final quiet = AppType.caption.copyWith(
      height: 18 / 13,
      color: colors.textSecondary,
    );
    final foot = quiet.copyWith(fontSize: 12, height: 16 / 12);
    final figure = AppType.sectionTitle.copyWith(
      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
      fontSize: scaler.scale(24),
      height: 1.25,
      fontWeight: FontWeight.w700,
      fontFeatures: AppType.tabular,
      color: colors.textPrimary,
    );
    final openDay = widget.onOpenDay;
    final spent = day != null && day.cents > 0;
    final opens = spent && openDay != null;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CarryLabel(
          child: Text(
            day == null
                ? data.label
                : '${appWeekdayShort(day.date)}, ${appDayShort(day.date)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: scaler,
            style: quiet,
          ),
        ),
        const SizedBox(height: Spacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: widget.hidden
              ? MoneyLabel(
                  _money(cents),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: figure,
                )
              : RollingAmount(value: cents / 100, digitsStyle: figure),
        ),
        const SizedBox(height: Spacing.xs),
        if (opens)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _entries(day.entries),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textScaler: scaler,
                  style: foot.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.accent,
                  ),
                ),
              ),
              Icon(AppIcons.chevronRight, size: 16, color: colors.accent),
            ],
          )
        else
          Text(
            day == null
                ? _wrapped(data.note, scaler)
                : spent
                ? _entries(day.entries)
                : 'Nothing spent',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textScaler: scaler,
            style: foot,
          ),
      ],
    );
    if (!opens) return MergeSemantics(child: words);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Builder(
          builder: (context) => GestureDetector(
            key: const Key('home-calendar-entries'),
            behavior: HitTestBehavior.opaque,
            onTap: () => TabCarry.from(context, () => openDay(day.date)),
            child: words,
          ),
        ),
      ),
    );
  }
}

/// The page moving along while the month opens: one scroll from start to end,
/// so the top bar settles once, after it. The page grows by the frame, which a
/// plain [ScrollPosition.animateTo] would run ahead of and stop at. A finger
/// on the page takes over.
class _Follow extends ScrollActivity {
  _Follow._(super.delegate, this._page, this._way, this._at)
    : _from = _page.pixels;

  static _Follow? start(ScrollPosition page, double way, double at) {
    if (page is! ScrollActivityDelegate) return null;
    final follow = _Follow._(page as ScrollActivityDelegate, page, way, at);
    page.beginActivity(follow);
    return follow;
  }

  final ScrollPosition _page;
  final double _from;
  final double _way;

  /// How far open the month was when this began.
  final double _at;
  bool _over = false;

  void to(double p) {
    if (_over) return;
    final target = _from + _way * ((p - _at) / (1 - _at)).clamp(0.0, 1.0);
    final next = math.min(target, _page.maxScrollExtent);
    if (next > _page.pixels) _page.setPixels(next);
  }

  void stop() {
    if (!_over) delegate.goIdle();
  }

  @override
  bool get shouldIgnorePointer => false;

  @override
  bool get isScrolling => true;

  @override
  double get velocity => 0;

  @override
  void dispose() {
    _over = true;
    super.dispose();
  }
}

/// Where everything stands, closed and open, for one width and text size.
@immutable
class _Shape {
  const _Shape({
    required this.width,
    required this.closed,
    required this.scale,
    required this.rows,
  });

  final double width;

  /// Height of the closed card's inside.
  final double closed;
  final double scale;
  final int rows;

  bool get _six => rows > 5;

  /// How much taller the closed card is than at the usual text size.
  double get _tall => closed / 122;

  /// The words' share of the closed card; the month has the rest. Larger text
  /// needs a little more.
  double get _share => 0.40 + 0.15 * (scale - 1);

  /// Between two columns of the small month, which fills its side: the last
  /// dot ends on the card's edge. Kept together on a wide screen.
  double get _step =>
      math.min(36 * scale, (width * (1 - _share) - _edge) / (6 + _lead));
  static const double _lead = 1.3;
  static const double _edge = 8;
  double get _last => width - _edge;
  double _smallX(int c) => _last - (6 - c) * _step;
  double _smallY(int r) =>
      ((_six ? 31 : 32) + r * (_six ? 16.6 : 20.4)) * _tall;
  double get dot => (_six ? 6.9 : 8.0) * math.min(_tall, _step / 21.8);

  double get divider => _smallX(0) - _lead * _step;
  double get textWidth => divider - Spacing.sm;

  double get _cell => width / 7;
  double get _row => 48 * scale;
  double get _head => 124 * scale;

  double height(double p) => lerpDouble(closed, _head + rows * _row - 8, p)!;
  double x(int c, double p) => lerpDouble(_smallX(c), (c + 0.5) * _cell, p)!;
  double letterY(double p) => lerpDouble(11 * _tall, 106 * scale, p)!;
  double numberY(int r) => _head + r * _row + 10 * scale;
  double dotY(int r, double p) =>
      lerpDouble(_smallY(r), _head + r * _row + 29 * scale, p)!;

  Rect day(int i) =>
      Rect.fromLTWH(i % 7 * _cell, _head - 10 + i ~/ 7 * _row, _cell, _row);

  int? dayAt(Offset at) {
    final r = ((at.dy - _head + 10) / _row).floor();
    if (r < 0 || r >= rows) return null;
    return r * 7 + (at.dx / _cell).floor().clamp(0, 6);
  }

  @override
  bool operator ==(Object other) =>
      other is _Shape &&
      other.width == width &&
      other.closed == closed &&
      other.scale == scale &&
      other.rows == rows;

  @override
  int get hashCode => Object.hash(width, closed, scale, rows);
}

/// The letters and numbers, laid out once.
class _Ink {
  _Ink(this.data, this.colors, this.scaler, this.font) {
    for (final (i, letter) in const [
      'S', 'M', 'T', 'W', 'T', 'F', 'S', //
    ].indexed) {
      final today = data.today >= 0 && i == data.today % 7;
      letters.add(
        _lay(
          letter,
          12,
          today ? colors.textPrimary : colors.textSecondary,
          strong: today,
        ),
      );
    }
  }

  final MonthDots data;
  final AppColors colors;
  final TextScaler scaler;
  final String? font;
  final List<TextPainter> letters = [];
  List<TextPainter?>? _numbers;
  final Map<int, TextPainter> _lit = {};

  /// Only an open month has numbers; laid out before it starts to open.
  List<TextPainter?> numbers() => _numbers ??= [
    for (final d in data.days)
      d.future && d.outside
          ? null
          : _lay('${d.number}', 13, switch (d) {
              DotDay(future: true) => _over(colors.textSecondary, 0.6),
              DotDay(outside: true) => _over(colors.textPrimary, 0.4),
              _ => colors.textPrimary,
            }),
  ];

  TextPainter lit(int i) => _lit[i] ??= _lay(
    '${data.days[i].number}',
    13,
    colors.accent,
    strong: true,
  );

  Color _over(Color color, double alpha) =>
      Color.alphaBlend(color.withValues(alpha: alpha), colors.card);

  TextPainter _lay(
    String text,
    double size,
    Color color, {
    bool strong = false,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: AppType.caption.copyWith(
        fontFamily: font,
        fontSize: size,
        fontWeight: strong ? FontWeight.w700 : null,
        fontFeatures: AppType.tabular,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  void dispose() {
    for (final t in [...letters, ...?_numbers, ..._lit.values]) {
      t?.dispose();
    }
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter({
    required this.data,
    required this.shape,
    required this.ink,
    required this.colors,
    required this.origin,
    required this.picked,
    required this.before,
    required this.p,
    required this.light,
    required this.describe,
    required this.onPick,
  }) : super(repaint: Listenable.merge([p, light]));

  final MonthDots data;
  final _Shape shape;
  final _Ink ink;
  final AppColors colors;
  final Offset origin;
  final int? picked;
  final int? before;
  final Animation<double> p;
  final Animation<double> light;

  /// What a day says to a screen reader; null while the month is closed.
  final String Function(DotDay day)? describe;
  final ValueChanged<int> onPick;

  bool _litBy(int? pick, int i) =>
      pick == null ? i ~/ 7 == data.week && !data.days[i].future : i == pick;

  /// Days of another month stand back, unless their week is the named one.
  double _strength(int? pick, int i) =>
      !data.days[i].outside || (pick == null && i ~/ 7 == data.week) ? 1 : 0.4;

  static void _text(Canvas canvas, TextPainter t, double x, double baseline) =>
      t.paint(
        canvas,
        Offset(
          x - t.width / 2,
          baseline - t.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );

  @override
  void paint(Canvas canvas, Size size) {
    final p = this.p.value;
    final u = light.value;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);

    final line = 1 - 3 * p;
    if (line > 0) {
      canvas.drawRect(
        Rect.fromLTRB(shape.divider, 8, shape.divider + 1, shape.closed - 8),
        Paint()
          ..color = colors.hairline.withValues(alpha: colors.hairline.a * line),
      );
    }

    final letter = lerpDouble(11, 12, p)! / 12;
    for (var c = 0; c < 7; c++) {
      canvas.save();
      canvas.translate(shape.x(c, p), shape.letterY(p));
      canvas.scale(letter);
      _text(canvas, ink.letters[c], 0, 0);
      canvas.restore();
    }

    final quiet = Color.alphaBlend(
      colors.accent.withValues(alpha: 0.30),
      colors.card,
    );
    final none = Color.alphaBlend(
      colors.textSecondary.withValues(alpha: 0.50),
      colors.card,
    );
    final ahead = Color.alphaBlend(
      colors.textPrimary.withValues(alpha: 0.14),
      colors.card,
    );
    final fill = Paint();
    final ring = Paint()..style = PaintingStyle.stroke;
    for (final (i, d) in data.days.indexed) {
      final at = Offset(shape.x(i % 7, p), shape.dotY(i ~/ 7, p));
      final strength = lerpDouble(
        _strength(before, i),
        _strength(picked, i),
        u,
      )!;
      if (d.future) {
        if (p < 1) {
          fill.color = ahead.withValues(alpha: (1 - p) * strength);
          canvas.drawCircle(at, 1.4, fill);
        }
        continue;
      }
      final lit = lerpDouble(
        _litBy(before, i) ? 1 : 0,
        _litBy(picked, i) ? 1 : 0,
        u,
      )!;
      if (d.cents <= 0) {
        ring
          ..strokeWidth = lerpDouble(1.25, 1.5, lit)!
          ..color = Color.lerp(
            none,
            colors.accent,
            lit,
          )!.withValues(alpha: strength);
        canvas.drawCircle(at, lerpDouble(2.2, 2.8, p)!, ring);
        continue;
      }
      final w = math.pow(d.size, 0.62);
      fill.color = Color.lerp(
        quiet,
        colors.accent,
        lit,
      )!.withValues(alpha: strength);
      canvas.drawCircle(
        at,
        lerpDouble(2.3 + (shape.dot - 2.3) * w, 2.5 + 6.5 * w, p)!,
        fill,
      );
    }

    final shown = ((p - 0.5) * 2).clamp(0.0, 1.0);
    if (shown > 0) {
      if (shown < 1) {
        canvas.saveLayer(
          Rect.fromLTRB(0, shape.letterY(p), shape.width, size.height),
          Paint()..color = colors.card.withValues(alpha: shown),
        );
      }
      for (final (i, plain) in ink.numbers().indexed) {
        if (plain == null) continue;
        final lit = picked == null
            ? i == data.today && !data.days[i].outside
            : i == picked;
        _text(
          canvas,
          lit ? ink.lit(i) : plain,
          shape.x(i % 7, p),
          shape.numberY(i ~/ 7),
        );
      }
      if (shown < 1) canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.data != data ||
      old.shape != shape ||
      old.ink != ink ||
      old.colors != colors ||
      old.origin != origin ||
      old.picked != picked ||
      old.before != before;

  @override
  SemanticsBuilderCallback? get semanticsBuilder {
    final say = describe;
    if (say == null) return null;
    return (size) => [
      for (final (i, d) in data.days.indexed)
        if (!d.future && !d.outside)
          CustomPainterSemantics(
            key: ValueKey(i),
            rect: shape.day(i).shift(origin),
            properties: SemanticsProperties(
              identifier: kCalendarDaySemantics,
              button: true,
              selected: i == picked,
              label: say(d),
              textDirection: TextDirection.ltr,
              onTap: () => onPick(i),
            ),
          ),
    ];
  }

  @override
  bool shouldRebuildSemantics(_DotsPainter old) =>
      old.data != data ||
      old.shape != shape ||
      old.picked != picked ||
      (old.describe == null) != (describe == null);
}
