// Part 3: the single place a card's saved QR file is painted. A missing file
// (e.g. a backup restored on another phone) falls back to a quiet glyph.
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../theme/app_icons.dart';

import '../theme/palette.dart';

class QrImage extends StatelessWidget {
  const QrImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
  });

  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (path.isEmpty || kIsWeb) {
      return Icon(
        AppIcons.qr,
        size: width ?? 24,
        color: colors.textSecondary,
      );
    }
    return Image.file(
      File(path),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => Icon(
        AppIcons.qr,
        size: width ?? 24,
        color: colors.textSecondary,
      ),
    );
  }
}
