import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart' show Sizes;
import 'app_icon.dart';

/// One consistent, finance-themed glyph family for accounts.
///
/// ACCOUNT is whose ledger an entry belongs to (never a payment method).
/// The custom tray-and-lines SVG marks the combined "All Accounts" view; Personal is a
/// plain outlined person and Business a plain outlined briefcase. Every glyph
/// is normal weight 400. Custom books render their stored icon key or a single
/// emoji at the same edge length, with no tile, fill or border around the
/// control. Icons are always neutral — the accent is reserved for the selected
/// account's label, primary buttons and selected tile borders.
class AccountIcon extends StatelessWidget {
  const AccountIcon({
    super.key,
    required this.iconType,
    required this.iconValue,
    this.size = Sizes.accountIcon,
    this.color,
    this.semanticLabel,
  });

  factory AccountIcon.all({
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: kAccountIconTypeIcon,
    iconValue: kAccountIconAll,
    size: size,
    color: color,
    semanticLabel: 'All Accounts',
  );

  factory AccountIcon.personal({
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: kAccountIconTypeIcon,
    iconValue: kAccountIconPersonal,
    size: size,
    color: color,
    semanticLabel: 'Personal account',
  );

  factory AccountIcon.business({
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: kAccountIconTypeIcon,
    iconValue: kAccountIconBusiness,
    size: size,
    color: color,
    semanticLabel: 'Business account',
  );

  /// Renders the account's persisted choice, including legacy code points.
  factory AccountIcon.forLedger(
    Ledger ledger, {
    Key? key,
    double size = Sizes.accountIcon,
    Color? color,
  }) => AccountIcon(
    key: key,
    iconType: ledger.iconType,
    iconValue: ledger.iconValue.isEmpty
        ? defaultAccountIconValue(ledger.id)
        : ledger.iconValue,
    size: size,
    color: color,
    semanticLabel: '${ledger.name} account',
  );

  final String iconType;
  final String iconValue;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.of(context).textSecondary;
    final emoji = iconType == kAccountIconTypeEmoji
        ? singleAccountEmoji(iconValue)
        : '';
    return Semantics(
      label: semanticLabel ?? 'Account icon',
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: emoji.isNotEmpty
              ? Text(
                  emoji,
                  maxLines: 1,
                  style: TextStyle(fontSize: size * 0.92, height: 1),
                )
              : _glyph(tint),
        ),
      ),
    );
  }

  Widget _glyph(Color tint) => iconValue == kAccountIconAll
      ? AccountAllGlyph(size: size, color: tint)
      : AppIcon(
        renderIcon(
          accountIconDataForKey(iconValue) ??
              Icons.account_balance_wallet_outlined,
        ),
        size: size,
        color: tint,
      );
}

/// The "All Accounts" glyph, a tray under two lines, drawn in the same square
/// box as an [Icon] of [size]. The shapes are those of
/// `assets/icons/account_all.svg`, which the computer page still uses: change
/// both together.
class AccountAllGlyph extends StatelessWidget {
  const AccountAllGlyph({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: _AccountAllPainter(color),
    ),
  );
}

class _AccountAllPainter extends CustomPainter {
  const _AccountAllPainter(this.color);

  final Color color;

  /// The SVG's path on its 24 x 24 grid, arcs as curves.
  static final Path _shape = Path()
    ..moveTo(8, 2.4)
    ..lineTo(16, 2.4)
    ..cubicTo(16.552285, 2.4, 17, 2.847715, 17, 3.4)
    ..cubicTo(17, 3.952285, 16.552285, 4.4, 16, 4.4)
    ..lineTo(8, 4.4)
    ..cubicTo(7.447715, 4.4, 7, 3.952285, 7, 3.4)
    ..cubicTo(7, 2.847715, 7.447715, 2.4, 8, 2.4)
    ..close()
    ..moveTo(6, 6)
    ..lineTo(18, 6)
    ..cubicTo(18.552285, 6, 19, 6.447715, 19, 7)
    ..cubicTo(19, 7.552285, 18.552285, 8, 18, 8)
    ..lineTo(6, 8)
    ..cubicTo(5.447715, 8, 5, 7.552285, 5, 7)
    ..cubicTo(5, 6.447715, 5.447715, 6, 6, 6)
    ..close()
    ..moveTo(4.5, 9.6)
    ..lineTo(19.5, 9.6)
    ..cubicTo(20.162742, 9.6, 20.7, 10.137258, 20.7, 10.8)
    ..lineTo(20.7, 17.5)
    ..cubicTo(20.7, 19.709139, 18.909139, 21.5, 16.7, 21.5)
    ..lineTo(7.3, 21.5)
    ..cubicTo(5.090861, 21.5, 3.3, 19.709139, 3.3, 17.5)
    ..lineTo(3.3, 10.8)
    ..cubicTo(3.3, 10.137258, 3.837258, 9.6, 4.5, 9.6)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(_shape, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_AccountAllPainter old) => old.color != color;
}

/// Keeps the emoji field to exactly one user-perceived character (a flag or
/// family emoji is several code points, so `runes` alone is not enough).
String singleAccountEmoji(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.characters.first.toString();
}
