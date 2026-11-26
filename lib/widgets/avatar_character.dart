import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Hair shapes for the eight illustrated avatars. All geometry is drawn in
/// code on a 64x64 canvas — there are no image assets.
enum AvatarHair { short, bun, longFringe, capBrim, curly, baldGlasses }

class AvatarCharacter {
  const AvatarCharacter({
    required this.id,
    required this.background,
    required this.skin,
    required this.hair,
    required this.hairStyle,
  });

  final String id;
  final Color background;
  final Color skin;
  final Color? hair;
  final AvatarHair hairStyle;
}

/// Eight diverse characters; hair shapes repeat where needed so every
/// background colour gets its own person.
const kAvatarCharacters = <AvatarCharacter>[
  AvatarCharacter(
    id: 'c1',
    background: Color(0xFFF4A091),
    skin: Color(0xFFF2C8A9),
    hair: Color(0xFF3B2B25),
    hairStyle: AvatarHair.short,
  ),
  AvatarCharacter(
    id: 'c2',
    background: Color(0xFF8FD1A6),
    skin: Color(0xFF8D5524),
    hair: Color(0xFF1C1512),
    hairStyle: AvatarHair.bun,
  ),
  AvatarCharacter(
    id: 'c3',
    background: Color(0xFF9DB8F2),
    skin: Color(0xFFF1C27D),
    hair: Color(0xFF6D4C41),
    hairStyle: AvatarHair.longFringe,
  ),
  AvatarCharacter(
    id: 'c4',
    background: Color(0xFFE8C76A),
    skin: Color(0xFFC68642),
    hair: Color(0xFF2D2016),
    hairStyle: AvatarHair.capBrim,
  ),
  AvatarCharacter(
    id: 'c5',
    background: Color(0xFFC9A6EE),
    skin: Color(0xFFE0AC69),
    hair: Color(0xFF2B1B14),
    hairStyle: AvatarHair.curly,
  ),
  AvatarCharacter(
    id: 'c6',
    background: Color(0xFF7FD0D0),
    skin: Color(0xFFF2D2B6),
    hair: null,
    hairStyle: AvatarHair.baldGlasses,
  ),
  AvatarCharacter(
    id: 'c7',
    background: Color(0xFFF0B27A),
    skin: Color(0xFF5C3317),
    hair: Color(0xFF0F0A08),
    hairStyle: AvatarHair.short,
  ),
  AvatarCharacter(
    id: 'c8',
    background: Color(0xFFA3A8B5),
    skin: Color(0xFFFFDBAC),
    hair: Color(0xFFB5651D),
    hairStyle: AvatarHair.longFringe,
  ),
];

AvatarCharacter characterById(String id) => kAvatarCharacters.firstWhere(
      (c) => c.id == id,
      orElse: () => kAvatarCharacters.first,
    );

/// Paints one 64x64 character: coloured circle, shoulders (#2f3b38), head at
/// (32,28) with r=11, a hair variant, dot eyes and a small smile.
class AvatarCharacterPainter extends CustomPainter {
  const AvatarCharacterPainter(this.character);

  final AvatarCharacter character;

  static const _shoulders = Color(0xFF2F3B38);
  static const _ink = Color(0xFF2F3B38);

  void _dot(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  void _oval(Canvas canvas, Rect rect, Color color) {
    canvas.drawOval(rect, Paint()..color = color);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipPath(Path()..addOval(Offset.zero & size));
    canvas.drawCircle(
      const Offset(32, 32),
      32,
      Paint()..color = character.background,
    );
    _oval(canvas, const Rect.fromLTWH(4, 44, 56, 42), _shoulders);
    canvas.restore();

    final hair = character.hair;
    if (hair != null) {
      switch (character.hairStyle) {
        case AvatarHair.short:
        case AvatarHair.bun:
          _oval(canvas, const Rect.fromLTWH(21, 13, 22, 19), hair);
          if (character.hairStyle == AvatarHair.bun) {
            _dot(canvas, const Offset(32, 11), 5, hair);
          }
          break;
        case AvatarHair.longFringe:
          _oval(canvas, const Rect.fromLTWH(20, 13, 24, 20), hair);
          _oval(canvas, const Rect.fromLTWH(20, 25, 5, 22), hair);
          _oval(canvas, const Rect.fromLTWH(39, 25, 5, 22), hair);
          break;
        case AvatarHair.capBrim:
          _oval(canvas, const Rect.fromLTWH(20, 12, 24, 13), hair);
          break;
        case AvatarHair.curly:
          _oval(canvas, const Rect.fromLTWH(21, 14, 22, 17), hair);
          for (final c in [
            const Offset(23, 16),
            const Offset(29, 12),
            const Offset(35, 12),
            const Offset(41, 16),
          ]) {
            _dot(canvas, c, 4, hair);
          }
          break;
        case AvatarHair.baldGlasses:
          break;
      }
    }

    _dot(canvas, const Offset(32, 28), 11, character.skin);

    if (hair != null) {
      if (character.hairStyle == AvatarHair.longFringe) {
        _oval(canvas, const Rect.fromLTWH(23, 16, 18, 5), hair);
      } else if (character.hairStyle == AvatarHair.capBrim) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(17, 21, 30, 4),
            const Radius.circular(2),
          ),
          Paint()..color = hair,
        );
      }
    }

    _dot(canvas, const Offset(28, 29), 1.4, _ink);
    _dot(canvas, const Offset(36, 29), 1.4, _ink);
    canvas.drawArc(
      const Rect.fromLTWH(28, 30, 8, 6),
      0,
      math.pi,
      false,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    if (character.hairStyle == AvatarHair.baldGlasses) {
      final paint = Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawCircle(const Offset(28, 29), 3.5, paint);
      canvas.drawCircle(const Offset(36, 29), 3.5, paint);
      canvas.drawLine(
        const Offset(31.5, 29),
        const Offset(32.5, 29),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant AvatarCharacterPainter oldDelegate) =>
      oldDelegate.character != character;
}
