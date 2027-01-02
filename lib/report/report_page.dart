// The one page every shared image and PDF is made of: event, group and
// Insights reports only say what stands on it.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_dates.dart';
import '../format.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/parts_bar.dart';

/// What a report says. [build] is called once for the picture and once for
/// the PDF, because a picture has rows where A4 has columns.
class Report {
  const Report({
    required this.head,
    required this.sections,
    required this.fileName,
    required this.made,
  });

  final ReportHead head;
  final List<ReportSection> sections;

  /// Without an extension.
  final String fileName;
  final DateTime made;
}

/// A titled part of the page. Its [rows] may continue on the next A4 page,
/// under the title again and, for a table, its column names.
class ReportSection {
  const ReportSection(this.title, this.rows, {this.note, this.columns});

  final String title;
  final String? note;
  final Widget? columns;
  final List<Widget> rows;
}

/// Entries a picture shows before "and 12 more", so a chat can still open it. The PDF always has them all.
const int kPictureRows = 20;

/// The [rows] a picture shows, with a line for the ones left out.
List<Widget> pictureRows(List<Widget> rows) => rows.length <= kPictureRows + 1
    ? rows
    : [
        ...rows.take(kPictureRows),
        ReportNote('and ${rows.length - kPictureRows} more'),
      ];

/// Paper sizes: a picture is a phone wide, a PDF page is A4 in points.
class ReportPaper extends InheritedWidget {
  const ReportPaper({
    super.key,
    required this.a4,
    this.logo,
    required super.child,
  });

  final bool a4;
  final ui.Image? logo;

  static const double pictureWidth = 393;
  static const double a4Width = 595;
  static const double a4Height = 842;
  static const double a4Top = 48;
  static const double a4Bottom = 32;
  static const double _footer = 34;

  /// Between the last row on an A4 page and its footer.
  static const double _clear = 14;

  /// The height A4 has for its blocks.
  static const double a4Room = a4Height - a4Top - a4Bottom - _footer - _clear;

  static double sideOf(bool a4) => a4 ? 48 : 24;
  static double widthOf(bool a4) => a4 ? a4Width : pictureWidth;

  static ReportPaper of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReportPaper>()!;

  /// The app's type sizes, set smaller on A4, which is read at arm's length.
  double get scale => a4 ? 0.72 : 1;

  /// The app icon, decoded once at the size it is drawn.
  static ui.Image? _logo;
  static Future<ui.Image?> loadLogo() async {
    if (_logo != null) return _logo;
    try {
      final data = await rootBundle.load('assets/icon/app_icon.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        targetWidth: 80,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      return _logo = frame.image;
    } catch (_) {
      return null; // The name alone then signs the page.
    }
  }

  @override
  bool updateShouldNotify(ReportPaper old) => old.a4 != a4 || old.logo != logo;
}

TextStyle _style(
  BuildContext context,
  TextStyle base, {
  double? size,
  Color? color,
  FontWeight? weight,
}) {
  final scale = ReportPaper.of(context).scale;
  return base.copyWith(
    fontSize: (size ?? base.fontSize!) * scale,
    letterSpacing: (base.letterSpacing ?? 0) * scale,
    color: color ?? AppColors.of(context).textPrimary,
    fontWeight: weight,
    fontFeatures: AppType.tabular,
  );
}

TextStyle _body(BuildContext context, {Color? color, FontWeight? weight}) =>
    _style(context, AppType.label, size: 15, color: color, weight: weight);

TextStyle _quiet(BuildContext context) => _style(
  context,
  AppType.caption,
  color: AppColors.of(context).textSecondary,
);

/// An amount on one line: it gets smaller rather than lose a digit.
class _Figure extends StatelessWidget {
  const _Figure(this.text, this.style, {this.right = true});

  final String text;
  final TextStyle style;
  final bool right;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: right ? Alignment.centerRight : Alignment.centerLeft,
    child: Text(text, maxLines: 1, style: style),
  );
}

class ReportRule extends StatelessWidget {
  const ReportRule({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.of(context).hairline,
    child: SizedBox(height: ReportPaper.of(context).a4 ? 0.6 : 1),
  );
}

/// One sheet of paper: [children], and the footer that signs it.
class ReportSheet extends StatelessWidget {
  const ReportSheet({
    super.key,
    required this.a4,
    required this.made,
    required this.children,
    this.logo,
    this.page = 1,
    this.pages = 1,
  });

  final bool a4;
  final DateTime made;
  final List<Widget> children;
  final ui.Image? logo;
  final int page;
  final int pages;

  @override
  Widget build(BuildContext context) {
    final side = ReportPaper.sideOf(a4);
    return ReportPaper(
      a4: a4,
      logo: logo,
      child: ColoredBox(
        color: DesignTokens.lightSurface,
        child: SizedBox(
          width: ReportPaper.widthOf(a4),
          height: a4 ? ReportPaper.a4Height : null,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              side,
              a4 ? ReportPaper.a4Top : 28,
              side,
              a4 ? ReportPaper.a4Bottom : 20,
            ),
            child: Column(
              mainAxisSize: a4 ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...children,
                if (a4) const Spacer() else const SizedBox(height: 28),
                ReportFooter(made: made, page: page, pages: pages),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo, the day it was made and, past one page, which page this is.
class ReportFooter extends StatelessWidget {
  const ReportFooter({
    super.key,
    required this.made,
    this.page = 1,
    this.pages = 1,
  });

  final DateTime made;
  final int page;
  final int pages;

  @override
  Widget build(BuildContext context) {
    final paper = ReportPaper.of(context);
    final scale = paper.scale;
    final day = dayStr(made);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ReportRule(),
        SizedBox(height: 14 * scale),
        Row(
          children: [
            if (paper.logo != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(5 * scale),
                child: RawImage(
                  image: paper.logo,
                  width: 20 * scale,
                  height: 20 * scale,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              SizedBox(width: 8 * scale),
            ],
            Expanded(child: Text('Made with Dhadda', style: _quiet(context))),
            Text(
              pages > 1 ? '$day  ·  Page $page of $pages' : day,
              style: _quiet(context),
            ),
          ],
        ),
      ],
    );
  }
}

/// The title, the one big figure, and up to three small ones.
class ReportHead extends StatelessWidget {
  const ReportHead({
    super.key,
    required this.title,
    required this.label,
    required this.amount,
    this.lines = const [],
    this.change,
    this.facts = const [],
  });

  final String title;
  final List<String> lines;
  final String label;
  final String amount;
  final String? change;
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    final a4 = ReportPaper.of(context).a4;
    final scale = ReportPaper.of(context).scale;
    final name = ReportTitle(title: title, lines: lines);
    final figure = Column(
      crossAxisAlignment: a4
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(label, style: _quiet(context)),
        SizedBox(height: 2 * scale),
        _Figure(
          amount,
          _style(context, AppType.balance, size: a4 ? 36 : 40),
          right: a4,
        ),
        if (change != null) ...[
          SizedBox(height: 4 * scale),
          Text(change!, style: _quiet(context)),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a4)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: name),
              const SizedBox(width: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: figure,
              ),
            ],
          )
        else ...[
          name,
          const SizedBox(height: 28),
          figure,
        ],
        if (facts.isNotEmpty) ...[
          SizedBox(height: 20 * scale),
          Row(
            children: [
              for (final (i, fact) in facts.indexed) ...[
                if (i > 0) SizedBox(width: 12 * scale),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(fact.$1, maxLines: 1, style: _quiet(context)),
                      SizedBox(height: 3 * scale),
                      _Figure(
                        fact.$2,
                        _style(context, AppType.value),
                        right: false,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// The name of the report and the quiet lines under it.
class ReportTitle extends StatelessWidget {
  const ReportTitle({super.key, required this.title, this.lines = const []});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scale = ReportPaper.of(context).scale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _style(context, AppType.sectionTitle, size: 24),
        ),
        for (final line in lines)
          Padding(
            padding: EdgeInsets.only(top: 4 * scale),
            child: Text(
              line,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: _style(
                context,
                AppType.label,
                color: colors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

/// Everything above a section's first row. [first] on a page has no line over
/// it; [again] marks a section that started on the page before.
class ReportSectionTop extends StatelessWidget {
  const ReportSectionTop(
    this.section, {
    super.key,
    this.first = false,
    this.again = false,
  });

  final ReportSection section;
  final bool first;
  final bool again;

  @override
  Widget build(BuildContext context) {
    final scale = ReportPaper.of(context).scale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) ...[
          SizedBox(height: 28 * scale),
          const ReportRule(),
          SizedBox(height: 20 * scale),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                again ? '${section.title}, continued' : section.title,
                style: _style(context, AppType.value, weight: FontWeight.w600),
              ),
            ),
            if (section.note != null && !again)
              Text(section.note!, style: _quiet(context)),
          ],
        ),
        SizedBox(height: 10 * scale),
        ?section.columns,
      ],
    );
  }
}

/// A name with a quiet line under it, and an amount.
class ReportRow extends StatelessWidget {
  const ReportRow(
    this.title,
    this.amount, {
    super.key,
    this.subtitle,
    this.share,
    this.caption,
    this.dot,
    this.tone,
  });

  final String title;
  final String amount;
  final String? subtitle;

  /// "23%", before the amount.
  final String? share;

  /// Under the amount.
  final String? caption;
  final Color? dot;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final scale = ReportPaper.of(context).scale;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 7 * scale),
      child: Row(
        children: [
          if (dot != null) ...[_Dot(dot!), SizedBox(width: 12 * scale)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _body(context),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: _quiet(context),
                  ),
              ],
            ),
          ),
          SizedBox(width: 16 * scale),
          if (share != null) ...[
            Text(share!, style: _quiet(context)),
            SizedBox(width: 16 * scale),
          ],
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: share == null ? 0 : 96 * scale,
              maxWidth: 150 * scale,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _Figure(
                  amount,
                  _body(context, color: tone, weight: FontWeight.w500),
                ),
                if (caption != null) Text(caption!, style: _quiet(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: SizedBox.square(dimension: 8 * ReportPaper.of(context).scale),
  );
}

/// A sentence where there is nothing to list.
class ReportNote extends StatelessWidget {
  const ReportNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 7 * ReportPaper.of(context).scale),
    child: Text(text, style: _quiet(context)),
  );
}

/// The columns of an A4 table: their names and widths. The last is an amount.
class ReportColumns {
  const ReportColumns(this.names, this.widths, {this.figures = 1});

  final List<String> names;
  final List<int> widths;

  /// How many columns, from the right, are amounts and end on the right.
  final int figures;

  Widget get head => _ReportTableRow(this, names, head: true);

  /// [main] is the column that names the row; the others are quieter.
  Widget row(List<String> cells, {int main = 0, Color? tone}) =>
      _ReportTableRow(this, cells, main: main, tone: tone);
}

class _ReportTableRow extends StatelessWidget {
  const _ReportTableRow(
    this.columns,
    this.cells, {
    this.head = false,
    this.main = 0,
    this.tone,
  });

  final ReportColumns columns;
  final List<String> cells;
  final bool head;
  final int main;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final quiet = AppColors.of(context).textSecondary;
    const size = 14.0;
    Widget cell(int i) {
      final figure = i >= cells.length - columns.figures;
      final style = head
          ? _quiet(context)
          : i == cells.length - 1
          ? _style(
              context,
              AppType.label,
              size: size,
              color: tone,
              weight: FontWeight.w500,
            )
          : _style(
              context,
              AppType.label,
              size: size,
              color: i == main || figure ? null : quiet,
            );
      if (figure) return _Figure(cells[i], style);
      return Text(
        cells[i],
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!head) const ReportRule(),
        Padding(
          padding: EdgeInsets.symmetric(vertical: head ? 4 : 5.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(flex: columns.widths[i], child: cell(i)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The shares of a total as one bar.
class ReportParts extends StatelessWidget {
  const ReportParts(this.parts, {super.key});

  final List<(double, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final scale = ReportPaper.of(context).scale;
    return Padding(
      padding: EdgeInsets.only(top: 4 * scale, bottom: 10 * scale),
      child: PartsBar(parts: parts, thickness: PartsBar.height * scale),
    );
  }
}

/// Bars side by side: spent and, unless [income] is off, income.
class ReportBars extends StatelessWidget {
  const ReportBars(this.bars, {super.key, this.income = true});

  final List<(String, double, double)> bars;
  final bool income;

  static const double _height = 110;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scale = ReportPaper.of(context).scale;
    final top = bars.fold(1.0, (m, b) => math.max(m, math.max(b.$2, b.$3)));
    Widget bar(double value, Color color, double width) => Container(
      width: width,
      height: value <= 0 ? 0 : math.max(2, value / top * _height * scale),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.vertical(top: Radius.circular(3 * scale)),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: 2 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (income) ...[
            _Legend([('Spent', colors.accent), ('Income', colors.held)]),
            SizedBox(height: 14 * scale),
          ],
          LayoutBuilder(
            builder: (context, box) {
              // Twelve months on a phone-wide picture still leave gaps.
              final cell = box.maxWidth / math.max(1, bars.length);
              final width = math.min(
                14 * scale,
                income ? (cell * 0.72 - 3 * scale) / 2 : cell * 0.5,
              );
              return SizedBox(
                height: _height * scale,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final b in bars)
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            bar(b.$2, colors.accent, width),
                            if (income) ...[
                              SizedBox(width: 3 * scale),
                              bar(b.$3, colors.held, width),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const ReportRule(),
          SizedBox(height: 6 * scale),
          Row(
            children: [
              for (final b in bars)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(b.$1, style: _quiet(context)),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Spending added up day by day, over the period before it.
class ReportTrend extends StatelessWidget {
  const ReportTrend({
    super.key,
    required this.now,
    required this.before,
    required this.days,
    required this.nowName,
    required this.beforeName,
    required this.from,
    required this.to,
  });

  final List<double> now;
  final List<double> before;

  /// How many days the full width stands for.
  final int days;
  final String nowName;
  final String beforeName;
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scale = ReportPaper.of(context).scale;
    return Padding(
      padding: EdgeInsets.only(top: 2 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (before.isNotEmpty) ...[
            _Legend([(nowName, colors.accent), (beforeName, colors.held)]),
            SizedBox(height: 14 * scale),
          ],
          SizedBox(
            height: 110 * scale,
            child: CustomPaint(
              painter: _TrendPainter(
                now: now,
                before: before,
                days: days,
                nowColor: colors.accent,
                beforeColor: colors.held,
                stroke: 2.5 * scale,
              ),
            ),
          ),
          const ReportRule(),
          SizedBox(height: 6 * scale),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(from, style: _quiet(context)),
              Text(to, style: _quiet(context)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.keys);

  final List<(String, Color)> keys;

  @override
  Widget build(BuildContext context) {
    final scale = ReportPaper.of(context).scale;
    return Wrap(
      spacing: 16 * scale,
      runSpacing: 4 * scale,
      children: [
        for (final (name, color) in keys)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Dot(color),
              SizedBox(width: 6 * scale),
              Text(name, style: _quiet(context)),
            ],
          ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter({
    required this.now,
    required this.before,
    required this.days,
    required this.nowColor,
    required this.beforeColor,
    required this.stroke,
  });

  final List<double> now;
  final List<double> before;
  final int days;
  final Color nowColor;
  final Color beforeColor;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final top = [...now, ...before, 1.0].reduce(math.max);
    void line(List<double> values, Color color) {
      if (values.length < 2) return;
      final span = math.max(1, days - 1);
      final path = Path();
      for (var i = 0; i < math.min(values.length, span + 1); i++) {
        final x = size.width * i / span;
        final y =
            size.height - stroke / 2 - values[i] / top * (size.height - stroke);
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }

    line(before, beforeColor);
    line(now, nowColor);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.now != now || old.before != before || old.nowColor != nowColor;
}

/// The categories of [totals], biggest first, under one bar of their shares.
List<Widget> categoryRows(
  Map<String, double> totals,
  Category Function(String id) categoryOf, {
  bool hidden = false,
}) {
  final entries = totals.entries.where((e) => e.value > 0).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final sum = entries.fold(0.0, (s, e) => s + e.value);
  // The bar and its rows take one colour from one place.
  Color tint(String id) =>
      Color.lerp(categoryOf(id).colorValue, DesignTokens.lightSurface, 0.18)!;
  return [
    ReportParts([for (final e in entries) (e.value, tint(e.key))]),
    for (final e in entries)
      ReportRow(
        categoryOf(e.key).name,
        moneyOrHidden(e.value, hidden),
        dot: tint(e.key),
        share: sharePercent(e.value, sum),
      ),
  ];
}

/// [items] by time. Those of the same moment stay in the order they came in,
/// which List.sort does not promise.
List<T> oldestFirst<T>(Iterable<T> items, int Function(T item) at) {
  final sorted = items.toList();
  mergeSort(sorted, compare: (a, b) => at(a).compareTo(at(b)));
  return sorted;
}

/// "23%", "<1%".
String sharePercent(double value, double total) {
  if (total <= 0) return '0%';
  final pct = value / total * 100;
  return pct > 0 && pct < 1 ? '<1%' : '${pct.round()}%';
}

/// The days a report covers, with the year once: "Dec 12 – 15, 2026".
String reportDates(DateTime a, DateTime b) {
  if (a.year == b.year && a.month == b.month && a.day == b.day) {
    return dayStr(a);
  }
  final sameYear =
      appMonthStr(a).split(' ').last == appMonthStr(b).split(' ').last;
  if (!sameYear) return '${dayStr(a)} – ${dayStr(b)}';
  final year = appMonthStr(b).split(' ').last;
  return appCalendar.isBs
      ? '${appDayRange(a, b)} $year'
      : '${appDayRange(a, b)}, $year';
}

/// [name] as part of a file name. A name with no Latin letters would leave
/// nothing, so it keeps its own script; only what files cannot hold goes.
String reportFileName(String name, String fallback) {
  final clean = name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|.\s-]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final short = String.fromCharCodes(clean.runes.take(40));
  return short.isEmpty ? fallback : short;
}
