// Turns a Report into files. It is laid out and drawn in a tree of its own,
// never in the page on screen, which therefore has nothing to redraw.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'report_page.dart';
import 'report_pdf.dart';

/// The pages of a report, and the theme they are drawn in.
class ReportRenderer {
  ReportRenderer({required this.view, required this.theme, this.logo});

  final ui.FlutterView view;

  /// Always a light one: paper is white.
  final ThemeData theme;
  final ui.Image? logo;

  /// Three pixels a dp: sharp on every phone.
  static const double pictureScale = 3;

  /// Past this many pixels some phones cannot hold a picture, so a very long
  /// one gets a little less sharp instead of failing.
  static const double _longest = 8192;

  /// 288 dots an inch on A4: print quality.
  static const double pdfScale = 4;

  /// A long PDF is 216, still clean in print, to stay small enough to send.
  static const double longPdfScale = 3;
  static const int _longPdf = 8;

  /// Rows measured before the screen gets its turn again.
  static const int _measured = 24;

  Widget picture(Report report) => ReportSheet(
    a4: false,
    made: report.made,
    logo: logo,
    children: [
      report.head,
      for (final section in report.sections) ...[
        ReportSectionTop(section),
        ...section.rows,
      ],
    ],
  );

  Future<Uint8List> png(Report report) async =>
      encode(await paint(picture(report), ReportPaper.pictureWidth));

  /// [image] as a PNG file; it is let go of afterwards.
  static Future<Uint8List> encode(ui.Image image) async {
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('No picture');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  }

  Future<ui.Image> paint(
    Widget child,
    double width, {
    double scale = pictureScale,
    double? longest = _longest,
  }) => _offscreen(child, width, (boundary) {
    final height = boundary.size.height;
    return boundary.toImage(
      pixelRatio: longest == null ? scale : math.min(scale, longest / height),
    );
  });

  /// The PDF, or null once [stopped] says nobody waits for it any more.
  Future<Uint8List?> pdf(
    Report report,
    List<Widget> pages, {
    bool Function()? stopped,
  }) async {
    final done = <PdfPicture>[];
    for (final page in pages) {
      if (stopped?.call() ?? false) return null;
      final image = await paint(
        page,
        ReportPaper.a4Width,
        scale: pages.length > _longPdf ? longPdfScale : pdfScale,
        longest: null,
      );
      try {
        final data = await image.toByteData();
        if (data == null) throw StateError('No picture');
        done.add(await packPage(data, image.width, image.height));
      } finally {
        image.dispose();
      }
    }
    return writePdf(
      done,
      title: report.head.title,
      width: ReportPaper.a4Width,
      height: ReportPaper.a4Height,
    );
  }

  /// The report on A4: each page takes what fits. A table goes on over the
  /// page; any other section moves to the next one whole, when it can.
  Future<List<Widget>> pages(Report report) async {
    final heads = <Widget>[report.head];
    for (final section in report.sections) {
      heads
        ..add(ReportSectionTop(section))
        ..add(ReportSectionTop(section, first: true))
        ..add(ReportSectionTop(section, first: true, again: true));
    }
    final tops = await _heights(heads);
    final rows = await _heights([
      for (final section in report.sections) ...section.rows,
    ]);

    final pages = <List<Widget>>[];
    var page = <Widget>[report.head];
    var used = tops[0];
    var row = 0;
    void turn() {
      pages.add(page);
      page = [];
      used = 0;
    }

    for (final (i, section) in report.sections.indexed) {
      if (section.rows.isEmpty) continue;
      final height = tops[1 + i * 3];
      final all = rows
          .sublist(row, row + section.rows.length)
          .fold(0.0, (a, b) => a + b);
      final whole =
          section.columns == null &&
          tops[2 + i * 3] + all <= ReportPaper.a4Room;
      if (used + height + (whole ? all : rows[row]) > ReportPaper.a4Room) {
        turn();
      }
      final first = page.isEmpty;
      page.add(heads[first ? 2 + i * 3 : 1 + i * 3]);
      used += first ? tops[2 + i * 3] : height;
      for (final (j, child) in section.rows.indexed) {
        if (j > 0 && used + rows[row] > ReportPaper.a4Room) {
          turn();
          page.add(heads[3 + i * 3]);
          used = tops[3 + i * 3];
        }
        page.add(child);
        used += rows[row++];
      }
    }
    pages.add(page);
    return [
      for (final (i, children) in pages.indexed)
        ReportSheet(
          a4: true,
          made: report.made,
          logo: logo,
          page: i + 1,
          pages: pages.length,
          children: children,
        ),
    ];
  }

  /// How high each of [children] is on A4.
  Future<List<double>> _heights(List<Widget> children) async {
    final heights = <double>[];
    for (var i = 0; i < children.length; i += _measured) {
      // Hundreds of entries: the screen draws its frames in between.
      if (i > 0) await Future<void>.delayed(Duration.zero);
      final some = children.sublist(
        i,
        math.min(i + _measured, children.length),
      );
      await _offscreen(
        ReportPaper(
          a4: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: some,
          ),
        ),
        ReportPaper.a4Width - 2 * ReportPaper.sideOf(true),
        (boundary) {
          RenderObject? node = boundary.child;
          while (node != null && node is! RenderFlex) {
            node = (node as RenderObjectWithChildMixin).child;
          }
          (node! as RenderFlex).visitChildren(
            (child) => heights.add((child as RenderBox).size.height),
          );
          return null;
        },
        paint: false,
      );
    }
    return heights;
  }

  Future<T> _offscreen<T>(
    Widget child,
    double width,
    Object? Function(RenderRepaintBoundary boundary) read, {
    bool paint = true,
  }) async {
    final boundary = RenderRepaintBoundary();
    final root = RenderView(
      view: view,
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints(
          minWidth: width,
          maxWidth: width,
          maxHeight: 100000,
        ),
      ),
      child: boundary,
    );
    final pipeline = PipelineOwner()..rootNode = root;
    root.prepareInitialFrame();
    final focus = FocusManager();
    final owner = BuildOwner(focusManager: focus);
    RenderObjectToWidgetElement<RenderBox>? element;
    try {
      element = RenderObjectToWidgetAdapter<RenderBox>(
        container: boundary,
        child: _paper(child),
      ).attachToRenderTree(owner);
      owner
        ..buildScope(element)
        ..finalizeTree();
      pipeline
        ..flushLayout()
        ..flushCompositingBits();
      if (paint) pipeline.flushPaint();
      final result = read(boundary);
      return (result is Future ? await result : result) as T;
    } finally {
      if (element != null) {
        RenderObjectToWidgetAdapter<RenderBox>(container: boundary)
            .attachToRenderTree(owner, element);
        owner
          ..buildScope(element)
          ..finalizeTree();
      }
      pipeline.rootNode = null;
      root.dispose();
      boundary.dispose();
      pipeline.dispose();
      focus.dispose();
    }
  }

  Widget _paper(Widget child) => Directionality(
    textDirection: TextDirection.ltr,
    child: paper(theme, child),
  );

  /// What a page needs around it, off the screen and in the preview alike.
  static Widget paper(ThemeData theme, Widget child) => MediaQuery(
    // The phone's text size is for its screen, not for paper; and a picture
    // is taken at once, so nothing may still be moving.
    data: const MediaQueryData(disableAnimations: true),
    child: Theme(
      data: theme,
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}
