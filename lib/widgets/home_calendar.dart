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
import '../theme/typography.dart';
import 'glance_card.dart' show GlanceMetrics;
import 'money_label.dart';
import 'rolling_amount.dart';
import 'scroll_activity.dart';
import 'spending_calendar.dart' show kCalendarDaySemantics;
import 'tab_carry.dart';

/// One day: its month (0 the earlier one, 1 the shown one) and its place there.
typedef _Day = ({int month, int day});

/// Home's Spending calendar: the week on the left, the month on the right with
/// a dot per day that grows with what was spent. The named week is the row in
/// full colour, so the two halves say the same thing.
///
/// A tap shows two months side by side in the same card: the dots become equal
/// circles around their dates, and the month before comes in where the words
/// were. A day tapped there is what the words say when they are back. One
/// value, 0 to 1, moves everything in between, and one painter draws it:
/// nothing is rebuilt from frame to frame.
class HomeCalendar extends StatefulWidget {
  const HomeCalendar({
    super.key,
    required this.data,
    required this.hidden,
    this.earlier,
    this.open,
    this.padding = EdgeInsets.zero,
    this.onOpenDay,
  });

  final MonthDots data;

  /// The month before. Null: before the calendar begins.
  final MonthDots? earlier;

  /// The hide-amounts eye: figures are masked, dots stay.
  final bool hidden;

  /// Whether the two months are open, shared with the card around it. Null: a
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
  );

  /// The colour moving from what was lit to what is.
  late final AnimationController _light = AnimationController(
    vsync: this,
    value: 1,
    duration: Duration(milliseconds: DesignTokens.motionDayTotalFade.round()),
  );

  /// The words leave before the month before arrives.
  late final CurvedAnimation _leave = CurvedAnimation(
    parent: _p,
    curve: const Interval(0, 0.4),
  );
  late final Animation<double> _words = ReverseAnimation(_leave);

  /// The picked day, and the one lit before it. Null: the week.
  _Day? _picked;
  _Day? _before;

  _Ink? _ink;
  _Shape? _shape;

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
    _leave.dispose();
    _p.dispose();
    _light.dispose();
    _ink?.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _onOpen() {
    final open = _opened;
    if (open) _ink?.numbers();
    setState(() {});
    if (_still) {
      _p.value = open ? 1 : 0;
      return;
    }
    // A picked day is seen lit for a moment before the card turns back.
    final picked = _picking;
    final time = DesignTokens.motionMonthOpen * (picked ? 1.25 : 1);
    final duration = Duration(milliseconds: time.round());
    ScrollActivityScope.maybeOf(context)?.hold(duration);
    _p.animateTo(
      open ? 1 : 0,
      duration: duration,
      curve: picked ? const Interval(0.2, 1, curve: Motion.ease) : Motion.ease,
    );
  }

  void _relight() => _still ? _light.value = 1 : _light.forward(from: 0);

  /// Shows [day] in the words, or the week again when it was picked already.
  void _pick(_Day day) {
    Haptics.selection();
    setState(() {
      _before = _picked;
      _picked = day == _picked ? null : day;
    });
    _relight();
    _picking = true;
    widget.open!.value = false;
    _picking = false;
  }

  bool _picking = false;

  void _toggle() {
    Haptics.selection();
    widget.open!.value = !_opened;
  }

  /// Open, a tap beside the days closes.
  void _tap(TapUpDetails details) {
    final day = _opened
        ? _shape!.dayAt(details.localPosition - widget.padding.topLeft)
        : null;
    if (day != null && _canPick(day)) return _pick(day);
    _toggle();
  }

  MonthDots? _month(int month) => month == 1 ? widget.data : widget.earlier;

  bool _canPick(_Day at) {
    final day = _month(at.month)?.days[at.day];
    return day != null && !day.future && !day.outside;
  }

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
            old.earlier != widget.earlier ||
            old.colors != colors ||
            old.scaler != scaler ||
            old.font != font ||
            old.hidden != widget.hidden) {
      // The painter that used it is replaced in this same build.
      old.dispose();
      _ink = null;
    }
    final ink = _ink ??= _Ink(
      widget.data,
      widget.earlier,
      colors,
      scaler,
      font,
      widget.hidden,
    );
    if (_opened) ink.numbers();

    return LayoutBuilder(
      builder: (context, constraints) {
        final shape = _shape = _Shape(
          width: constraints.maxWidth - widget.padding.horizontal,
          closed: metrics.card - 2 - 2 * Spacing.lg,
          scale: metrics.scale,
          rows: widget.data.rows,
          earlierRows: widget.earlier?.rows ?? 0,
        );
        final face = RepaintBoundary(
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  key: const Key('home-calendar-dots'),
                  painter: _DotsPainter(
                    data: widget.data,
                    earlier: widget.earlier,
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
                    onClose: _toggle,
                  ),
                ),
              ),
              Positioned(
                left: widget.padding.left,
                top: widget.padding.top,
                width: shape.textWidth,
                height: shape.closed,
                child: IgnorePointer(
                  ignoring: _opened,
                  child: ExcludeSemantics(
                    excluding: _opened,
                    child: FadeTransition(
                      opacity: _words,
                      child: AnimatedBuilder(
                        animation: _p,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _text(colors, scaler),
                        ),
                        builder: (context, text) => Transform.translate(
                          offset: Offset(-14 * _p.value, 0),
                          child: text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        final sized = SizedBox(
          height: shape.closed + widget.padding.vertical,
          child: face,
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
        // A picked day speaks for itself, and may lead to its entries.
        final picked = _picked != null;
        return Semantics(
          container: true,
          explicitChildNodes: picked,
          button: true,
          label: picked
              ? 'Spending calendar'
              : [
                  data.label,
                  _money(data.weekCents),
                  if (data.note.isNotEmpty) data.note,
                ].join(', '),
          onTapHint: 'show two months',
          onTap: _toggle,
          excludeSemantics: !picked,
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
  Widget _text(AppColors colors, TextScaler scaler) {
    final data = widget.data;
    final day = _picked == null
        ? null
        : _month(_picked!.month)!.days[_picked!.day];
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

/// Where everything stands, closed and open, for one width and text size.
@immutable
class _Shape {
  const _Shape({
    required this.width,
    required this.closed,
    required this.scale,
    required this.rows,
    required this.earlierRows,
  });

  final double width;

  /// Height of the card's inside, the same closed and open.
  final double closed;
  final double scale;
  final int rows;
  final int earlierRows;

  int _rowsOf(int month) => month == 1 ? rows : earlierRows;
  bool _six(int month) => _rowsOf(month) > 5;

  /// How much taller the card is than at the usual text size.
  double get _tall => closed / 122;

  // Closed: one month beside the words.

  /// The words' share of the closed card; the month has the rest. Larger text
  /// needs a little more.
  double get _share => 0.40 + 0.15 * (scale - 1);

  /// Between two columns of the small month, which fills its side: the last
  /// dot ends on the card's edge. Kept together on a wide screen.
  double get _step =>
      math.min(36 * scale, (width * (1 - _share) - _edge) / (6 + _lead));
  static const double _lead = 1.3;
  static const double _edge = 8;
  double _smallX(int c) => width - _edge - (6 - c) * _step;
  double _smallY(int month, int r) =>
      _six(month) ? (31 + r * 16.6) * _tall : (32 + r * 20.4) * _tall;
  double dot(int month) =>
      (_six(month) ? 6.9 : 8.0) * math.min(_tall, _step / 21.8);

  double get divider => _smallX(0) - _lead * _step;
  double get textWidth => divider - Spacing.sm;

  // Open: two months, each in its half. Both stand on the rows of the longer.

  static const double _gutter = 26;
  double get half => (width - _gutter) / 2;
  bool get _tight => _six(0) || _six(1);

  /// A day's circle.
  double get circle =>
      math.min((_tight ? 6.2 : 7.3) * _tall, half / 6.66 * 0.42);
  double get _column => (half - 2 * circle) / 6;
  double get _row => (_tight ? 17.2 : 20.4) * _tall;
  double left(int month) => month == 1 ? width - half : 0;
  double _openX(int month, int c) => left(month) + circle + c * _column;
  double _openY(int r) => (_tight ? 30 : 32.5) * _tall + r * _row;

  /// The dates, which have to stay inside their circles.
  double get number => math.min((_tight ? 8.5 : 9) * scale, circle * 1.37);

  /// Baseline of the letters and of the months' names.
  double get head => 11 * _tall;

  double x(int month, int c, double p) =>
      lerpDouble(_smallX(c), _openX(month, c), p)!;
  double y(int month, int r, double p) =>
      lerpDouble(_smallY(month, r), _openY(r), p)!;
  double line(double p) => lerpDouble(divider, width / 2 - 0.5, p)!;

  Rect day(int month, int i) => Rect.fromCenter(
    center: Offset(_openX(month, i % 7), _openY(i ~/ 7)),
    width: _column,
    height: _row,
  );

  Rect title(int month) =>
      Rect.fromLTRB(left(month), -4, left(month) + half, _openY(0) - _row / 2);

  /// The day nearest to [at] in the open card, if there is one.
  _Day? dayAt(Offset at) {
    final month = at.dx < width / 2 ? 0 : 1;
    final c = ((at.dx - _openX(month, 0)) / _column).round();
    final r = ((at.dy - _openY(0)) / _row).round();
    if (c < 0 || c > 6 || r < 0 || r >= _rowsOf(month)) return null;
    return (month: month, day: r * 7 + c);
  }

  @override
  bool operator ==(Object other) =>
      other is _Shape &&
      other.width == width &&
      other.closed == closed &&
      other.scale == scale &&
      other.rows == rows &&
      other.earlierRows == earlierRows;

  @override
  int get hashCode => Object.hash(width, closed, scale, rows, earlierRows);
}

/// How a date is written.
enum _Tone { spent, none, ahead, today, picked }

/// The letters, numbers and names, laid out once.
class _Ink {
  _Ink(
    this.data,
    this.earlier,
    this.colors,
    this.scaler,
    this.font,
    this.hidden,
  );

  final MonthDots data;
  final MonthDots? earlier;
  final AppColors colors;
  final TextScaler scaler;
  final String? font;
  final bool hidden;

  /// Dates are laid out at this size and painted at the shape's.
  static const double numberSize = 9;

  static const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  late final List<TextPainter> letters = [
    for (final letter in _letters) _lay(letter, 11, colors.textSecondary),
  ];

  /// Today's letter, over the month that has it.
  late final TextPainter? today = data.today < 0
      ? null
      : _lay(
          _letters[data.today % 7],
          11,
          colors.textPrimary,
          weight: FontWeight.w700,
        );

  /// Name and total of each month.
  late final List<(TextPainter, TextPainter)?> titles = [
    for (final month in [earlier, data])
      month == null
          ? null
          : (
              _lay(
                month.name,
                11.5,
                colors.textPrimary,
                weight: FontWeight.w500,
              ),
              _lay(
                moneyOrHidden(month.monthCents / 100, hidden),
                11.5,
                colors.textSecondary,
              ),
            ),
  ];

  final Map<(int, _Tone), TextPainter> _numbers = {};

  /// Only the open card has dates and names; laid out before it opens. The two
  /// months share them.
  void numbers() {
    titles;
    for (final month in [earlier, data]) {
      for (final (i, d) in (month?.days ?? const <DotDay>[]).indexed) {
        if (!d.outside) number(d, toneOf(d, today: i == month!.today));
      }
    }
  }

  static _Tone toneOf(DotDay d, {required bool today}) => today
      ? _Tone.today
      : d.future
      ? _Tone.ahead
      : d.cents > 0
      ? _Tone.spent
      : _Tone.none;

  /// Quiet on purpose (owner, 2026-12-28): the shade of the circle speaks
  /// first, the date only when looked for.
  TextPainter number(DotDay d, _Tone tone) => _numbers[(d.number, tone)] ??=
      _lay('${d.number}', numberSize, switch (tone) {
        _Tone.spent => colors.textPrimary.withValues(alpha: 0.60),
        _Tone.none => colors.textSecondary.withValues(alpha: 0.80),
        _Tone.ahead => colors.textSecondary.withValues(alpha: 0.42),
        _Tone.today => colors.textPrimary.withValues(alpha: 0.82),
        _Tone.picked => colors.onAccent,
      }, weight: tone == _Tone.picked ? FontWeight.w700 : null);

  TextPainter _lay(
    String text,
    double size,
    Color color, {
    FontWeight? weight,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: AppType.caption.copyWith(
          fontFamily: font,
          fontSize: size,
          fontWeight: weight,
          fontFeatures: AppType.tabular,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    _all.add(painter);
    return painter;
  }

  final List<TextPainter> _all = [];

  void dispose() {
    for (final t in _all) {
      t.dispose();
    }
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter({
    required this.data,
    required this.earlier,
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
    required this.onClose,
  }) : super(repaint: Listenable.merge([p, light]));

  final MonthDots data;
  final MonthDots? earlier;
  final _Shape shape;
  final _Ink ink;
  final AppColors colors;
  final Offset origin;
  final _Day? picked;
  final _Day? before;
  final Animation<double> p;
  final Animation<double> light;

  /// What a day says to a screen reader; null while the card is closed.
  final String Function(DotDay day)? describe;
  final ValueChanged<_Day> onPick;
  final VoidCallback onClose;

  /// The month that is there closed as well: the picked day's.
  int get _front => picked?.month ?? 1;

  MonthDots? _month(int month) => month == 1 ? data : earlier;

  bool _named(_Day? pick, int month, int i) =>
      pick == null && month == 1 && i ~/ 7 == data.week;

  double _lit(_Day? pick, int month, int i) {
    final on = pick == null
        ? _named(pick, month, i) && !data.days[i].future
        : pick == (month: month, day: i);
    return on ? 1 : 0;
  }

  static double _pick(_Day? pick, int month, int i) =>
      pick == (month: month, day: i) ? 1 : 0;

  /// Days of another month stand back, unless their week is the named one.
  double _strength(_Day? pick, int month, int i) =>
      !_month(month)!.days[i].outside || _named(pick, month, i) ? 1 : 0.4;

  static void _text(
    Canvas canvas,
    TextPainter t,
    double x,
    double baseline, {
    double scale = 1,
    double anchor = 0.5,
  }) {
    final up = t.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    if (scale == 1) {
      t.paint(canvas, Offset(x - t.width * anchor, baseline - up));
      return;
    }
    canvas
      ..save()
      ..translate(x, baseline)
      ..scale(scale);
    t.paint(canvas, Offset(-t.width * anchor, -up));
    canvas.restore();
  }

  /// Draws [what] at [alpha], through a layer only while it is changing.
  void _faded(Canvas canvas, double alpha, VoidCallback what) {
    if (alpha <= 0) return;
    if (alpha >= 1) return what();
    canvas.saveLayer(
      Rect.fromLTRB(-16, -8, shape.width + 16, shape.closed + 8),
      Paint()..color = colors.card.withValues(alpha: alpha),
    );
    what();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = this.p.value;
    final front = _front;
    final other = 1 - front;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);

    // On its way past a month that crosses the card, the line steps out.
    final line = front == 1 ? 1.0 : (2 * p - 1).abs();
    canvas.drawRect(
      Rect.fromLTWH(shape.line(p), 8, 1, shape.closed - 16),
      Paint()
        ..color = colors.hairline.withValues(alpha: colors.hairline.a * line),
    );

    _faded(canvas, 1 - 2.5 * p, () {
      for (var c = 0; c < 7; c++) {
        final today = front == 1 && data.today >= 0 && c == data.today % 7;
        _text(
          canvas,
          today ? ink.today! : ink.letters[c],
          shape.x(front, c, p),
          shape.head,
        );
      }
    });

    _days(canvas, front, p);
    if (p > 0) {
      final late = ((p - 0.4) / 0.6).clamp(0.0, 1.0);
      // A month that goes over to the other side needs it empty first.
      final beside = front == 1 ? late : ((p - 0.72) / 0.28).clamp(0.0, 1.0);
      void more() {
        if (_month(other) == null) return;
        canvas.save();
        canvas.translate((other == 1 ? 14 : -14) * (1 - p), 0);
        _days(canvas, other, 1);
        _dates(canvas, other, 1);
        canvas.restore();
      }

      _faded(canvas, late, () {
        _dates(canvas, front, p);
        if (beside == late) more();
      });
      if (beside != late) _faded(canvas, beside, more);
    }
    canvas.restore();
  }

  /// A month's circles. Closed, a day's spending is its size; open, its shade.
  void _days(Canvas canvas, int month, double p) {
    final u = light.value;
    final dots = _month(month)!;
    final full = shape.dot(month);
    final circle = shape.circle;
    final gone = (1 - 2 * p).clamp(0.0, 1.0);
    Color over(Color color, double alpha) =>
        Color.alphaBlend(color.withValues(alpha: alpha), colors.card);
    final none = over(colors.textSecondary, 0.50);
    final ahead = over(colors.textPrimary, 0.14);
    final fill = Paint();
    final ring = Paint()..style = PaintingStyle.stroke;
    for (final (i, d) in dots.days.indexed) {
      final today = i == dots.today;
      final lit = lerpDouble(
        _lit(before, month, i),
        _lit(picked, month, i),
        u,
      )!;
      final pick = lerpDouble(
        _pick(before, month, i),
        _pick(picked, month, i),
        u,
      )!;
      final strength = lerpDouble(
        _strength(before, month, i),
        _strength(picked, month, i),
        u,
      )!;
      // Open, only the month's own days with something to say have a circle.
      final spent = d.cents > 0;
      final stays = d.outside
          ? 0.0
          : spent || today
          ? 1.0
          : pick;
      final shown = strength * lerpDouble(gone, 1, stays)!;
      if (shown <= 0) continue;
      final at = Offset(shape.x(month, i % 7, p), shape.y(month, i ~/ 7, p));
      if (d.future) {
        fill.color = ahead.withValues(alpha: shown);
        canvas.drawCircle(at, 1.4, fill);
        continue;
      }
      if (!spent) {
        if (pick > 0 && p > 0) {
          fill.color = colors.accent.withValues(alpha: pick * p);
          canvas.drawCircle(at, lerpDouble(2.2, circle, p)!, fill);
        }
        final color = Color.lerp(none, colors.accent, lit)!;
        final hair = today ? colors.accent.withValues(alpha: 0.45) : color;
        ring
          ..strokeWidth = lerpDouble(1.25 + 0.25 * lit, 1, p)!
          ..color = Color.lerp(
            color,
            hair,
            p,
          )!.withValues(alpha: shown * lerpDouble(1, hair.a, p)!);
        canvas.drawCircle(
          at,
          lerpDouble(2.2, lerpDouble(3, circle, stays), p)!,
          ring,
        );
        continue;
      }
      fill.color = over(
        colors.accent,
        lerpDouble(
          lerpDouble(0.30, 1, lit),
          lerpDouble(0.08 + 0.20 * d.size, 1, pick),
          p,
        )!,
      ).withValues(alpha: shown);
      final small = 2.3 + (full - 2.3) * math.pow(d.size, 0.62);
      final radius = lerpDouble(small, circle, p)!;
      canvas.drawCircle(at, radius, fill);
      if (today && p > 0) {
        ring
          ..strokeWidth = 1
          ..color = colors.accent.withValues(alpha: 0.45 * p * (1 - pick));
        canvas.drawCircle(at, radius, ring);
      }
    }
  }

  /// A month's name, total and dates.
  void _dates(Canvas canvas, int month, double p) {
    final (name, total) = ink.titles[month]!;
    // Both months are written in one size, small enough for the longer.
    var most = 0.0;
    for (final title in ink.titles) {
      if (title == null) continue;
      most = math.max(most, title.$1.width + title.$2.width);
    }
    final fit = math.min(1.0, (shape.half - 8) / most);
    final left = shape.left(month);
    _text(canvas, name, left, shape.head, scale: fit, anchor: 0);
    _text(canvas, total, left + shape.half, shape.head, scale: fit, anchor: 1);

    final size = shape.number;
    final scale = size / ink.scaler.scale(_Ink.numberSize);
    final dots = _month(month)!;
    final chosen = light.value < 0.5 ? before : picked;
    for (final (i, d) in dots.days.indexed) {
      if (d.outside) continue;
      final tone = chosen == (month: month, day: i)
          ? _Tone.picked
          : _Ink.toneOf(d, today: i == dots.today);
      _text(
        canvas,
        ink.number(d, tone),
        shape.x(month, i % 7, p),
        shape.y(month, i ~/ 7, p) + size * 0.355,
        scale: scale,
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.data != data ||
      old.earlier != earlier ||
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
      for (final month in [0, 1])
        if (_month(month) case final dots?) ...[
          CustomPainterSemantics(
            key: ValueKey('month$month'),
            rect: shape.title(month).shift(origin),
            properties: SemanticsProperties(
              button: true,
              label:
                  '${dots.name}, '
                  '${moneyOrHidden(dots.monthCents / 100, ink.hidden)} spent',
              hint: 'Closes the calendar',
              textDirection: TextDirection.ltr,
              onTap: onClose,
            ),
          ),
          for (final (i, d) in dots.days.indexed)
            if (!d.future && !d.outside)
              CustomPainterSemantics(
                key: ValueKey((month, i)),
                rect: shape.day(month, i).shift(origin),
                properties: SemanticsProperties(
                  identifier: kCalendarDaySemantics,
                  button: true,
                  selected: picked == (month: month, day: i),
                  label: say(d),
                  textDirection: TextDirection.ltr,
                  onTap: () => onPick((month: month, day: i)),
                ),
              ),
        ],
    ];
  }

  @override
  bool shouldRebuildSemantics(_DotsPainter old) =>
      old.data != data ||
      old.earlier != earlier ||
      old.shape != shape ||
      old.picked != picked ||
      (old.describe == null) != (describe == null);
}
