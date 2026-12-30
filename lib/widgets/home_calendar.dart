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

/// Home's Spending calendar: the week in words on the left, the month on the
/// right as one square per day that is deeper the more was spent. No spending
/// is an empty outline, a day to come a faint square, today has a ring.
///
/// A tap shows two months side by side in the same card: the squares shrink
/// around their dates, and the month before comes in where the words were. A
/// day tapped there is what the words say when they are back. One value, 0 to
/// 1, moves everything in between, and one painter draws it: nothing is rebuilt
/// from frame to frame.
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

  /// The hide-amounts eye: figures are masked, squares stay.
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
          inside: metrics.inside,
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
                height: shape.inside,
                child: IgnorePointer(
                  ignoring: _opened,
                  child: ExcludeSemantics(
                    excluding: _opened,
                    child: FadeTransition(
                      opacity: _words,
                      child: AnimatedBuilder(
                        animation: _p,
                        child: Align(
                          alignment: Alignment.bottomLeft,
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
          height: shape.inside + widget.padding.vertical,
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

  /// The left side, under the card's name: whose figure it is, the figure, one
  /// line about it.
  Widget _text(AppColors colors, TextScaler scaler) {
    final data = widget.data;
    final day = _picked == null
        ? null
        : _month(_picked!.month)!.days[_picked!.day];
    final cents = day?.cents ?? data.weekCents;
    final quiet = AppType.label.copyWith(color: colors.textSecondary);
    final figure = AppType.figure.inFont(context).copyWith(
      fontSize: scaler.scale(28),
      height: 34 / 28,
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
        const SizedBox(height: 2),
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
                  style: quiet.copyWith(
                    fontWeight: FontWeight.w500,
                    color: colors.accent,
                  ),
                ),
              ),
              Icon(AppIcons.chevronRight, size: 16, color: colors.accent),
            ],
          )
        else
          _note(
            day == null
                ? data.note
                : spent
                ? _entries(day.entries)
                : 'Nothing spent',
            colors,
            scaler,
            quiet,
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

  /// "9% less than last week": the change itself in its colour.
  static Widget _note(
    String note,
    AppColors colors,
    TextScaler scaler,
    TextStyle quiet,
  ) {
    final change = RegExp(r'^(\d+%\+? )(less|more)\b').firstMatch(note);
    return Text.rich(
      TextSpan(
        children: [
          if (change != null)
            TextSpan(
              text: change[0],
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: change[2] == 'less' ? colors.income : colors.textPrimary,
              ),
            ),
          TextSpan(text: note.substring(change?.end ?? 0)),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textScaler: scaler,
      style: quiet,
    );
  }
}

/// Where everything stands, closed and open, for one width and text size.
///
/// How much accent the busiest day's square holds while the dates are on it:
/// at most 46%, less where a theme's accent would swallow the date (4.5:1).
@visibleForTesting
double calendarDepth(AppColors colors) {
  var depth = 0.46;
  while (depth > 0.2 &&
      contrastRatio(
            colors.textPrimary,
            Color.alphaBlend(
              colors.accent.withValues(alpha: depth),
              colors.card,
            ),
          ) <
          4.5) {
    depth -= 0.01;
  }
  return depth;
}

/// Every cell is a rectangle that moves and shrinks from one place to the
/// other; both sides fill the same inside.
@immutable
class _Shape {
  const _Shape({
    required this.width,
    required this.inside,
    required this.scale,
    required this.rows,
    required this.earlierRows,
  });

  final double width;

  /// Height of the card's inside, the same closed and open.
  final double inside;
  final double scale;
  final int rows;
  final int earlierRows;

  int _rowsOf(int month) => month == 1 ? rows : earlierRows;

  // Closed: one month beside the words, seven columns that end on the card's
  // edge under their letters.

  /// The month's share of the card, and never wider than its cells look good.
  double get _monthWidth =>
      math.min(206 * scale, width * (206 / 313 - 0.10 * (scale - 1)));
  double get _smallLeft => width - _monthWidth;
  static const double _smallGap = 4;
  double get _smallTop => 24 * scale;

  Rect _small(int month, int i) {
    final w = (_monthWidth - 6 * _smallGap) / 7;
    final rows = math.max(5, _rowsOf(month));
    final h = (inside - _smallTop - (rows - 1) * _smallGap) / rows;
    return Rect.fromLTWH(
      _smallLeft + (i % 7) * (w + _smallGap),
      _smallTop + (i ~/ 7) * (h + _smallGap),
      w,
      h,
    );
  }

  double get textWidth => _smallLeft - Spacing.sm;

  // Open: two months, each in its half. Both stand on the rows of the longer.

  static const double _gutter = 21;
  static const double _openGap = 3;
  double get half => (width - _gutter) / 2;
  double left(int month) => month == 1 ? width - half : 0;

  /// The line with a month's name and total, under the card's own.
  double get _titleTop => 34 * scale;
  double get _titleHeight => 32 * scale;
  double get titleLine => _titleTop + _titleHeight / 2;

  double get _cellWidth => (half - 6 * _openGap) / 7;
  double get _cellHeight {
    final rows = math.max(5, math.max(this.rows, earlierRows));
    final room = inside - _titleTop - _titleHeight;
    return math.min(23 * scale, (room - (rows - 1) * _openGap) / rows);
  }

  Rect _open(int month, int i) => Rect.fromLTWH(
    left(month) + (i % 7) * (_cellWidth + _openGap),
    _titleTop + _titleHeight + (i ~/ 7) * (_cellHeight + _openGap),
    _cellWidth,
    _cellHeight,
  );

  Rect cell(int month, int i, double p) =>
      Rect.lerp(_small(month, i), _open(month, i), p)!;

  /// The dates, which have to stay inside their squares.
  double get number =>
      math.min(12 * scale, math.min(_cellWidth * 0.66, _cellHeight * 0.72));

  /// The middle of a day's square and the space to its neighbours.
  Rect day(int month, int i) => _open(month, i).inflate(_openGap / 2);

  Rect title(int month) =>
      Rect.fromLTWH(left(month), _titleTop, half, _titleHeight);

  /// The day nearest to [at] in the open card, if there is one.
  _Day? dayAt(Offset at) {
    final month = at.dx < width / 2 ? 0 : 1;
    final first = day(month, 0);
    final c = ((at.dx - first.left) / first.width).floor();
    final r = ((at.dy - first.top) / first.height).floor();
    if (c < 0 || c > 6 || r < 0 || r >= _rowsOf(month)) return null;
    return (month: month, day: r * 7 + c);
  }

  @override
  bool operator ==(Object other) =>
      other is _Shape &&
      other.width == width &&
      other.inside == inside &&
      other.scale == scale &&
      other.rows == rows &&
      other.earlierRows == earlierRows;

  @override
  int get hashCode => Object.hash(width, inside, scale, rows, earlierRows);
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
  static const double numberSize = 12;

  static const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  late final List<TextPainter> letters = [
    for (final letter in _letters) _lay(letter, 12, colors.textSecondary),
  ];

  /// Today's letter, over the month that has it.
  late final TextPainter? today = data.today < 0
      ? null
      : _lay(
          _letters[data.today % 7],
          12,
          colors.accent,
          weight: FontWeight.w700,
        );

  /// The card's name: over two lines closed, on one when it is open.
  late final List<TextPainter> name = [
    for (final word in const ['Spending', 'calendar'])
      _lay(word, 16, colors.textPrimary, weight: FontWeight.w700),
  ];
  late final double space = _lay(' ', 16, colors.textPrimary).width;

  /// Name and total of each month.
  late final List<(TextPainter, TextPainter)?> titles = [
    for (final month in [earlier, data])
      month == null
          ? null
          : (
              _lay(
                month.name,
                14,
                colors.textPrimary,
                weight: FontWeight.w500,
              ),
              _lay(
                moneyOrHidden(month.monthCents / 100, hidden),
                14,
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

  /// The shade of the square speaks first, the date only when looked for.
  TextPainter number(DotDay d, _Tone tone) => _numbers[(d.number, tone)] ??=
      _lay('${d.number}', numberSize, switch (tone) {
        _Tone.spent || _Tone.today => colors.textPrimary,
        _Tone.none || _Tone.ahead => colors.textSecondary,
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

  static double _pick(_Day? pick, int month, int i) =>
      pick == (month: month, day: i) ? 1 : 0;

  /// Written from [x], or up to it, or around it, with its middle on [y].
  static void _text(
    Canvas canvas,
    TextPainter t,
    double x,
    double y, {
    double scale = 1,
    double anchor = 0.5,
  }) {
    canvas
      ..save()
      ..translate(x, y)
      ..scale(scale);
    t.paint(canvas, Offset(-t.width * anchor, -t.height / 2));
    canvas.restore();
  }

  /// Draws [what] at [alpha], through a layer only while it is changing.
  void _faded(Canvas canvas, double alpha, VoidCallback what) {
    if (alpha <= 0) return;
    if (alpha >= 1) return what();
    canvas.saveLayer(
      Rect.fromLTRB(-16, -8, shape.width + 16, shape.inside + 8),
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

    _name(canvas, p);
    _faded(canvas, 1 - 2.5 * p, () {
      for (var c = 0; c < 7; c++) {
        final today = front == 1 && data.today >= 0 && c == data.today % 7;
        final cell = shape.cell(front, c, 0);
        _text(
          canvas,
          today ? ink.today! : ink.letters[c],
          cell.center.dx,
          8 * shape.scale,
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

  /// "Spending" stays; "calendar" goes from under it to beside it.
  void _name(Canvas canvas, double p) {
    final [first, second] = ink.name;
    final fit = math.min(
      1.0,
      shape.textWidth / math.max(first.width, second.width),
    );
    final scale = lerpDouble(fit, 1, p)!;
    final line = 22 * shape.scale;
    final middle = lerpDouble(line / 2, 12 * shape.scale, p)!;
    _text(canvas, first, 0, middle, scale: scale, anchor: 0);
    _text(
      canvas,
      second,
      lerpDouble(0, first.width + ink.space, p)!,
      middle + lerpDouble(line, 0, p)!,
      scale: scale,
      anchor: 0,
    );
  }

  late final double _deepest = calendarDepth(colors);

  /// A month's squares, deeper the more was spent on their day.
  void _days(Canvas canvas, int month, double p) {
    final u = light.value;
    final dots = _month(month)!;
    Color over(Color color, double alpha) =>
        Color.alphaBlend(color.withValues(alpha: alpha), colors.card);
    final ahead = over(colors.track, 0.5);
    final fill = Paint();
    final ring = Paint()..style = PaintingStyle.stroke;
    final radius = Radius.circular(lerpDouble(8, 6, p)!);
    for (final (i, d) in dots.days.indexed) {
      if (d.outside) continue;
      final cell = shape.cell(month, i, p);
      final square = RRect.fromRectAndRadius(cell, radius);
      final pick = lerpDouble(
        _pick(before, month, i),
        _pick(picked, month, i),
        u,
      )!;
      if (d.future) {
        // Open, a day to come is only its date.
        if (p < 1) {
          canvas.drawRRect(
            square,
            fill..color = ahead.withValues(alpha: 1 - p),
          );
        }
        continue;
      }
      final spent = d.cents > 0;
      if (spent || pick > 0) {
        final deep = spent
            ? lerpDouble(
                0.08 + 0.72 * d.size,
                0.06 + (_deepest - 0.06) * d.size,
                p,
              )!
            : 0.0;
        canvas.drawRRect(
          square,
          fill..color = over(colors.accent, lerpDouble(deep, 1, pick)!),
        );
      }
      if (!spent && pick < 1) {
        canvas.drawRRect(
          square.deflate(0.5),
          ring
            ..strokeWidth = 1
            ..color = colors.track.withValues(
              alpha: colors.track.a * (1 - pick),
            ),
        );
      }
      if (i == dots.today) {
        // A ring around the square, with the card showing between the two.
        canvas
          ..drawRRect(
            square.inflate(1),
            ring
              ..strokeWidth = 2
              ..color = colors.card,
          )
          ..drawRRect(
            square.inflate(2.75),
            ring
              ..strokeWidth = 1.5
              ..color = colors.accent,
          );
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
    final line = shape.titleLine;
    final left = shape.left(month);
    _text(canvas, name, left, line, scale: fit, anchor: 0);
    _text(canvas, total, left + shape.half, line, scale: fit, anchor: 1);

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
        shape.cell(month, i, p).center.dx,
        shape.cell(month, i, p).center.dy,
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
