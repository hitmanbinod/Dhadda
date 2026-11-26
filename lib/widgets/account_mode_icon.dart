import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';

/// The three predefined account-mode glyphs used in Home's header.
///
/// A user-created ledger deliberately has no mode: it keeps the icon the user
/// picked for it everywhere (account sheet, entry forms), so these glyphs never
/// replace or override custom account icons.
enum AccountMode { personal, business, all }

/// Resolves an individual book id to a predefined mode.
/// Custom and unknown ids return null so callers keep their own icon.
AccountMode? accountModeOf(String? ledgerId) => switch (ledgerId) {
  kPersonalLedgerId => AccountMode.personal,
  kBusinessLedgerId => AccountMode.business,
  _ => null,
};

/// Resolves a typed [AccountSelection] to a header mode. Only the combined
/// view and the two built-in books map to a predefined glyph; a custom book
/// returns null and is rendered with its user-chosen icon instead.
AccountMode? accountModeOfSelection(AccountSelection selection) =>
    selection.isAll ? AccountMode.all : accountModeOf(selection.ledgerId);

/// One outline glyph for the active account mode. All three are painted with
/// the same stroke, caps, joins and 24dp design box so they read as one family.
class AccountModeIcon extends StatelessWidget {
  const AccountModeIcon(
    this.mode, {
    super.key,
    this.size = DesignTokens.homeSwitchIcon,
    this.color,
  });

  final AccountMode mode;

  /// Icon edge length in logical pixels; the stroke stays 1.8px at any size.
  final double size;

  /// Defaults to the theme's secondary foreground role. Surfaces that render
  /// the glyph on an accent tile (the account sheet) can pass that role in.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      key: Key('account-mode-${mode.name}'),
      size: Size.square(size),
      painter: _AccountModePainter(
        mode: mode,
        color: color ?? AppColors.of(context).textSecondary,
      ),
    );
  }
}

class _AccountModePainter extends CustomPainter {
  const _AccountModePainter({required this.mode, required this.color});

  final AccountMode mode;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.scale(scale);
    switch (mode) {
      case AccountMode.personal:
        _paintPersonal(canvas, paint);
      case AccountMode.business:
        _paintBusiness(canvas, paint);
      case AccountMode.all:
        _paintAll(canvas, paint);
    }
    canvas.restore();
  }

  /// Circular head over a curved shoulder line. No filled avatar.
  void _paintPersonal(Canvas canvas, Paint paint) {
    canvas.drawOval(const Rect.fromLTWH(8.85, 4.45, 6.3, 6.3), paint);
    canvas.drawPath(
      Path()
        ..moveTo(5.4, 19.2)
        ..cubicTo(5.4, 15.6, 8.2, 13.4, 12, 13.4)
        ..cubicTo(15.8, 13.4, 18.6, 15.6, 18.6, 19.2),
      paint,
    );
  }

  /// Briefcase body, handle and a small central clasp.
  void _paintBusiness(Canvas canvas, Paint paint) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3.2, 7.4, 17.6, 11.6),
        const Radius.circular(2.2),
      ),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(9.2, 7.4)
        ..lineTo(9.2, 6.2)
        ..cubicTo(9.2, 5.2, 10.2, 4.6, 12, 4.6)
        ..cubicTo(13.8, 4.6, 14.8, 5.2, 14.8, 6.2)
        ..lineTo(14.8, 7.4),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(10.6, 11.4, 2.8, 2.2),
        const Radius.circular(0.7),
      ),
      paint,
    );
  }

  /// Three stacked account layers, with a check on the top one. Deliberately
  /// not a group/people glyph: it reads "all accounts selected".
  void _paintAll(Canvas canvas, Paint paint) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4.0, 4.2, 16.0, 6.6),
        const Radius.circular(2.0),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(5.4, 12.0, 13.2, 3.2),
        const Radius.circular(1.5),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6.8, 16.4, 10.4, 3.0),
        const Radius.circular(1.4),
      ),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(9.5, 7.4)
        ..lineTo(11.4, 9.2)
        ..lineTo(14.7, 5.8),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _AccountModePainter oldDelegate) =>
      mode != oldDelegate.mode || color != oldDelegate.color;
}
