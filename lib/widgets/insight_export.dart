import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../insight_layout.dart';
import '../theme/tokens.g.dart';
import 'insight_report.dart';

/// Renders the dedicated report widgets (never a screenshot of the live page)
/// and shares them through the platform share sheet.
abstract final class InsightExporter {
  static const double pixelRatio = 3;

  /// Paints [child] offscreen, waits for it to be drawn, then rasterises it.
  static Future<ui.Image> render(
    BuildContext context, {
    required GlobalKey boundaryKey,
    required Widget child,
    double width = ReportLayout.width,
    Color background = DesignTokens.lightBg,
  }) async {
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -10000,
        top: 0,
        width: width,
        child: RepaintBoundary(
          key: boundaryKey,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Material(
              color: background,
              child: child,
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame;
      // The frame that just ended can be one that began without the entry.
      await WidgetsBinding.instance.endOfFrame;
      final context = boundaryKey.currentContext;
      if (context == null) throw StateError('Report did not paint');
      final boundary = context.findRenderObject() as RenderRepaintBoundary;
      return await boundary.toImage(pixelRatio: pixelRatio);
    } finally {
      entry.remove();
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  static Future<Uint8List> png(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('Could not encode the report image');
    return data.buffer.asUint8List();
  }

  static String _name(InsightReportInfo info, String ext) {
    final d = info.generatedAt;
    final stamp = '${d.year}${d.month.toString().padLeft(2, '0')}'
        '${d.day.toString().padLeft(2, '0')}';
    return 'dhadda-insights-$stamp.$ext';
  }

  static Future<void> shareImage(
    BuildContext context, {
    required InsightReportInfo info,
    required List<InsightCard> sections,
  }) async {
    final key = GlobalKey();
    final image = await render(
      context,
      boundaryKey: key,
      child: InsightReportDocument(info: info, sections: sections),
    );
    final bytes = await png(image);
    image.dispose();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: _name(info, 'png'),
            mimeType: 'image/png',
          ),
        ],
        subject: 'Dhadda insights',
        text: 'My Dhadda spending report',
      ),
    );
  }

  static Future<void> sharePdf(
    BuildContext context, {
    required InsightReportInfo info,
    required List<InsightCard> sections,
  }) async {
    final pages = ReportLayout.paginate(sections);
    final document = pw.Document();
    for (var i = 0; i < pages.length; i++) {
      final key = GlobalKey();
      final image = await render(
        context,
        boundaryKey: key,
        child: InsightReportPage(
          info: info,
          cards: pages[i],
          page: i + 1,
          pages: pages.length,
        ),
      );
      final bytes = await png(image);
      final w = image.width;
      final h = image.height;
      image.dispose();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(
            pw.MemoryImage(bytes),
            width: PdfPageFormat.a4.width,
            height: PdfPageFormat.a4.height,
            fit: pw.BoxFit.fill,
          ),
        ),
      );
      // Keep the byte list alive for the life of the document.
      _pages.add(bytes);
      assert(w > 0 && h > 0);
    }
    final bytes = await document.save();
    _pages.clear();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            name: _name(info, 'pdf'),
            mimeType: 'application/pdf',
          ),
        ],
        subject: 'Dhadda insights',
        text: 'My Dhadda spending report',
      ),
    );
  }

  /// PdfImage.file decodes lazily in some versions; holding the PNG bytes until
  /// save keeps them alive even on those implementations.
  static final List<Uint8List> _pages = <Uint8List>[];
}
