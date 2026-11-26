// character_avatar.dart  -- EXACT copy of the approved canvas characters. Do not redraw, rescale or "improve" anything.
// Drawing space is 64x64. The whole picture is scaled uniformly by size/64 and clipped to a circle. No other transforms.
import 'package:flutter/material.dart';

class AvatarCharacter {
  const AvatarCharacter(this.id, this.bg, this.skin, this.skinShade, this.hair, this.shirt, this.style, {this.cap});
  final String id; final Color bg, skin, skinShade, hair, shirt; final String style; final Color? cap;
}

const List<AvatarCharacter> kAvatarCharacters = [
  AvatarCharacter('short', Color(0xFFF6B5A8), Color(0xFFF3CFAE), Color(0xFFE6B994), Color(0xFF3A2A22), Color(0xFF2F4858), 'short'),
  AvatarCharacter('bun', Color(0xFFA8DCB8), Color(0xFFB8825A), Color(0xFFA06F49), Color(0xFF1F1714), Color(0xFFF2EDE4), 'bun'),
  AvatarCharacter('long', Color(0xFFB4C7F5), Color(0xFFF3CFAE), Color(0xFFE6B994), Color(0xFF7A4A2B), Color(0xFF3B3F66), 'long'),
  AvatarCharacter('cap', Color(0xFFEFD58A), Color(0xFFC68C62), Color(0xFFB07A52), Color(0xFF2A2321), Color(0xFF3A4A46), 'cap', cap: Color(0xFFE8604C)),
  AvatarCharacter('curly', Color(0xFFD3B8F0), Color(0xFF8D5A3C), Color(0xFF7A4B30), Color(0xFF1F1714), Color(0xFFF0B65A), 'curly'),
  AvatarCharacter('glasses', Color(0xFF9FDCDC), Color(0xFFF6D8BD), Color(0xFFE8C3A2), Color(0xFF5A4A40), Color(0xFF4A5A8A), 'glasses'),
  AvatarCharacter('beard', Color(0xFFF7C59A), Color(0xFFD9A77C), Color(0xFFC59168), Color(0xFF2A2321), Color(0xFF5A7D6A), 'beard'),
  AvatarCharacter('bob', Color(0xFFC9CCD6), Color(0xFFF3CFAE), Color(0xFFE6B994), Color(0xFFB5532D), Color(0xFF8A5A7A), 'bob'),
];

const _shirt = 'M8 64 C8 52 19 45.5 32 45.5 C45 45.5 56 52 56 64 Z';
const _neckline = 'M26.5 45.8 Q32 54 37.5 45.8 Z';
const _browL = 'M26.2 24.6 Q28 23.6 29.8 24.4';
const _browR = 'M34.2 24.4 Q36 23.6 37.8 24.6';
const _nose = 'M31.2 30.4 Q32 31.3 32.8 30.4';
const _mouth = 'M29.2 32.6 Q32 35.2 34.8 32.6';
const _hairShort = 'M21.4 26 C20.8 17 26 13.5 32 13.5 C38 13.5 43.2 17 42.6 26 C40.6 22 36.8 20.2 32 20.2 C27.2 20.2 23.4 22 21.4 26 Z';
const _longBack = 'M20.6 27 C20 16 25 12.5 32 12.5 C39 12.5 44 16 43.4 27 L44.2 43 L38.4 43 L38.4 31 L25.6 31 L25.6 43 L19.8 43 Z';
const _longFront = 'M21.8 26 C23.6 19 28 17 32 17 C36 17 40.4 19 42.2 26 C39.6 23.2 36 21.6 32 21.6 C28 21.6 24.4 23.2 21.8 26 Z';
const _cap = 'M21.2 25 C21.2 16.5 26 13 32 13 C38 13 42.8 16.5 42.8 25 Z';
const _beard = 'M21.8 29.5 C22 38.5 26.5 42.2 32 42.2 C37.5 42.2 42 38.5 42.2 29.5 C40.4 33.8 36.8 35 32 35 C27.2 35 23.6 33.8 21.8 29.5 Z';
const _bobBack = 'M20.8 28 C20.2 16.5 25 12.8 32 12.8 C39 12.8 43.8 16.5 43.2 28 L43.2 37 Q43.2 39.4 40.8 39 L38.4 38.6 L38.4 31 L25.6 31 L25.6 38.6 L23.2 39 Q20.8 39.4 20.8 37 Z';
const _bobFront = 'M21.8 26.5 C22.6 19.2 27 16.6 32 16.6 C37 16.6 41.4 19.2 42.2 26.5 C39 22.8 35.6 21.4 32 21.4 C28.4 21.4 25 22.8 21.8 26.5 Z';
const _curls = [Offset(22.4, 24.2), Offset(26.6, 17.8), Offset(32, 15.6), Offset(37.4, 17.8), Offset(41.6, 24.2)];

Path _p(String d) {
  final path = Path();
  final t = RegExp(r'[MLHVCQZ]|-?\d*\.?\d+').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0; double x = 0, y = 0; var cmd = '';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    if (RegExp(r'[A-Z]').hasMatch(t[i])) cmd = t[i++];
    switch (cmd) {
      case 'M': x = n(); y = n(); path.moveTo(x, y); cmd = 'L'; break;
      case 'L': x = n(); y = n(); path.lineTo(x, y); break;
      case 'H': x = n(); path.lineTo(x, y); break;
      case 'V': y = n(); path.lineTo(x, y); break;
      case 'C': { final a = n(), b = n(), c = n(), e = n(), f = n(), g = n(); path.cubicTo(a, b, c, e, f, g); x = f; y = g; break; }
      case 'Q': { final a = n(), b = n(), c = n(), e = n(); path.quadraticBezierTo(a, b, c, e); x = c; y = e; break; }
      case 'Z': path.close(); break;
    }
  }
  return path;
}

class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({super.key, required this.index, this.size = 64});
  final int index; final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _CharacterPainter(kAvatarCharacters[index % kAvatarCharacters.length])));
}

class _CharacterPainter extends CustomPainter {
  _CharacterPainter(this.c);
  final AvatarCharacter c;
  Paint _f(Color col, [double o = 1]) => Paint()..color = col.withOpacity(o)..style = PaintingStyle.fill;
  Paint _s(Color col, double w) => Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    const dark = Color(0xFF2A2321);
    canvas.save();
    canvas.scale(size.width / 64.0);
    canvas.drawCircle(const Offset(32, 32), 32, _f(c.bg));
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(32, 32), radius: 32)));
    canvas.translate(0, 2); // fixed optical centring of the figure inside the circle; do not change
    canvas.drawPath(_p(_shirt), _f(c.shirt));
    // back hair (behind head, over shirt)
    if (c.style == 'bun') canvas.drawCircle(const Offset(32, 11.5), 4.6, _f(c.hair));
    if (c.style == 'long') canvas.drawPath(_p(_longBack), _f(c.hair));
    if (c.style == 'bob') canvas.drawPath(_p(_bobBack), _f(c.hair));
    if (c.style == 'curly') for (final o in _curls) canvas.drawCircle(o, 5, _f(c.hair));
    canvas.drawPath(_p(_neckline), _f(c.skinShade));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 33, 8, 12), const Radius.circular(3)), _f(c.skinShade));
    canvas.drawCircle(const Offset(21.7, 28.5), 2.3, _f(c.skin));
    canvas.drawCircle(const Offset(42.3, 28.5), 2.3, _f(c.skin));
    canvas.drawCircle(const Offset(32, 27), 10.5, _f(c.skin));
    final beard = c.style == 'beard';
    if (beard) canvas.drawPath(_p(_beard), _f(c.hair));
    if (!beard) {
      canvas.drawCircle(const Offset(25.3, 31.8), 2, _f(const Color(0xFFEF8A80), .35));
      canvas.drawCircle(const Offset(38.7, 31.8), 2, _f(const Color(0xFFEF8A80), .35));
    }
    canvas.drawCircle(const Offset(28.2, 28), 1.4, _f(dark));
    canvas.drawCircle(const Offset(35.8, 28), 1.4, _f(dark));
    canvas.drawCircle(const Offset(28.6, 27.5), .45, _f(Colors.white));
    canvas.drawCircle(const Offset(36.2, 27.5), .45, _f(Colors.white));
    canvas.drawPath(_p(_nose), _s(const Color(0xFF784628).withOpacity(.55), 1.1));
    canvas.drawPath(_p(_browL), _s(c.hair, 1));
    canvas.drawPath(_p(_browR), _s(c.hair, 1));
    canvas.drawPath(_p(_mouth), _s(beard ? const Color(0xFFF7E3D0) : dark, 1.3));
    // front hair
    if (c.style == 'short' || c.style == 'bun' || c.style == 'beard') canvas.drawPath(_p(_hairShort), _f(c.hair));
    if (c.style == 'long') canvas.drawPath(_p(_longFront), _f(c.hair));
    if (c.style == 'bob') canvas.drawPath(_p(_bobFront), _f(c.hair));
    if (c.style == 'cap') {
      canvas.drawPath(_p(_cap), _f(c.cap!));
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(22, 23.6, 20, 3.2), const Radius.circular(1.6)), _f(c.cap!));
      canvas.drawCircle(const Offset(32, 13), 1.2, _f(c.cap!));
    }
    if (c.style == 'glasses') {
      final g = _s(dark, 1.3);
      canvas.drawCircle(const Offset(27.9, 28), 3.7, g);
      canvas.drawCircle(const Offset(36.1, 28), 3.7, g);
      canvas.drawLine(const Offset(31.6, 28), const Offset(32.4, 28), g);
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _CharacterPainter old) => old.c != c;
}
