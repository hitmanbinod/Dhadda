// A PDF whose pages are pictures, written by hand: a few objects and one
// compressed image a page. Pages are pictures because the phone's own text
// engine shapes Devanagari, which PDF fonts alone do not.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, kIsWeb;

/// One page's picture, ready to stand in the PDF.
class PdfPicture {
  const PdfPicture(this.data, this.width, this.height, {this.packed = true});

  final Uint8List data;
  final int width;
  final int height;

  /// False where there is no zlib (a browser): plain RGB bytes.
  final bool packed;
}

/// Compresses [rgba] (fully opaque, [width] x [height]) away from the screen's
/// thread, so nothing on it stutters.
Future<PdfPicture> packPage(ByteData rgba, int width, int height) =>
    compute(_pack, (
      rgba: rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      width: width,
      height: height,
    ));

PdfPicture _pack(({Uint8List rgba, int width, int height}) page) {
  final (:rgba, :width, :height) = page;
  if (kIsWeb) {
    final rgb = Uint8List(width * height * 3);
    for (var i = 0, o = 0; i < rgba.length; i += 4) {
      rgb[o++] = rgba[i];
      rgb[o++] = rgba[i + 1];
      rgb[o++] = rgba[i + 2];
    }
    return PdfPicture(rgb, width, height, packed: false);
  }
  final data = ZLibEncoder(level: 6).convert(_rows(rgba, width, height));
  return PdfPicture(
    data is Uint8List ? data : Uint8List.fromList(data),
    width,
    height,
  );
}

/// RGB rows, each stored as its difference from the row above (the PNG "up"
/// filter): on a mostly white page nearly all of it is zeros.
Uint8List _rows(Uint8List rgba, int width, int height) {
  final stride = width * 4;
  final out = Uint8List((width * 3 + 1) * height);
  var o = 0;
  for (var y = 0; y < height; y++) {
    out[o++] = 2;
    var i = y * stride;
    final end = i + stride;
    if (y == 0) {
      for (; i < end; i += 4) {
        out[o++] = rgba[i];
        out[o++] = rgba[i + 1];
        out[o++] = rgba[i + 2];
      }
    } else {
      for (; i < end; i += 4) {
        out[o++] = rgba[i] - rgba[i - stride];
        out[o++] = rgba[i + 1] - rgba[i + 1 - stride];
        out[o++] = rgba[i + 2] - rgba[i + 2 - stride];
      }
    }
  }
  return out;
}

/// The whole file, one picture filling each page of [width] x [height] points.
Uint8List writePdf(
  List<PdfPicture> pages, {
  required String title,
  required double width,
  required double height,
}) {
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void text(String s) => out.add(latin1.encode(s));
  void object(String body, [Uint8List? stream]) {
    offsets.add(out.length);
    text('${offsets.length} 0 obj\n$body\n');
    if (stream != null) {
      text('stream\n');
      out.add(stream);
      text('\nendstream\n');
    }
    text('endobj\n');
  }

  // Bytes over 127 in the first comment mark the file as binary.
  out.add([...latin1.encode('%PDF-1.5\n%'), 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
  // 1 catalog, 2 page tree, 3 title, then three objects a page.
  object('<< /Type /Catalog /Pages 2 0 R >>');
  final kids = [for (var i = 0; i < pages.length; i++) '${4 + i * 3} 0 R'];
  object('<< /Type /Pages /Count ${pages.length} /Kids [${kids.join(' ')}] >>');
  object('<< /Title ${_utf16(title)} /Producer (Dhadda) >>');
  for (final (i, page) in pages.indexed) {
    final n = 4 + i * 3;
    object(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $width $height] '
      '/Resources << /XObject << /P ${n + 2} 0 R >> >> '
      '/Contents ${n + 1} 0 R >>',
    );
    final draw = latin1.encode('q $width 0 0 $height 0 0 cm /P Do Q');
    object('<< /Length ${draw.length} >>', draw);
    final filter = page.packed
        ? '/Filter /FlateDecode /DecodeParms << /Predictor 15 /Colors 3 '
              '/BitsPerComponent 8 /Columns ${page.width} >> '
        : '';
    object(
      '<< /Type /XObject /Subtype /Image /Width ${page.width} '
      '/Height ${page.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 '
      '$filter/Length ${page.data.length} >>',
      page.data,
    );
  }
  final xref = out.length;
  text('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final at in offsets) {
    text('${at.toString().padLeft(10, '0')} 00000 n \n');
  }
  text(
    'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 3 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return out.takeBytes();
}

/// A PDF string that can hold any script.
String _utf16(String s) =>
    '<FEFF${s.codeUnits.map((u) => u.toRadixString(16).padLeft(4, '0')).join()}>';
